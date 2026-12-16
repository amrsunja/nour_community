// =============================================================================
// zakat-nisab Edge Function
// -----------------------------------------------------------------------------
// Replaces EsakoAPI (esakoapi.org is gone). Returns the live Nisab for money
// in every currency the Zakat calculator supports, so the app computes the
// 2.5% itself against the right threshold IN THE USER'S CURRENCY (EsakoAPI
// only knew USD).
//
// Prices (public data, no key needed):
//   * gold / silver spot, USD per troy ounce: https://api.gold-api.com
//   * USD exchange rates:                     https://open.er-api.com
// They are cached in public.zakat_metal_prices (service role only) and
// refreshed at most every CACHE_TTL. When a provider is down the last cached
// prices are returned with `stale: true`; with nothing cached the function
// answers 503 { key: "zakat_prices_unavailable" }.
//
// Response:
//   {
//     updated_at: ISO date, stale: boolean,
//     nisab_silver_grams: 595, nisab_gold_grams: 85,
//     currencies: {
//       "EUR": { gold_per_gram, silver_per_gram, nisab_silver, nisab_gold },
//       ...
//     }
//   }
// The operative Nisab is the silver one (lower threshold, the most
// beneficial to the poor), as the calculator always used.
// =============================================================================

import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { corsHeaders } from "../_shared/cors.ts";
import { jsonResponse } from "../_shared/errors.ts";
import { serviceClient, userClient } from "../_shared/supabase.ts";

const CURRENCIES = ["USD", "EUR", "GBP", "SAR", "AED", "MAD"] as const;
const GRAMS_PER_TROY_OUNCE = 31.1034768;
const NISAB_SILVER_GRAMS = 595;
const NISAB_GOLD_GRAMS = 85;
const CACHE_TTL_MS = 6 * 60 * 60 * 1000; // 6 h
const FETCH_TIMEOUT_MS = 6000;

interface Prices {
  gold_usd_per_gram: number;
  silver_usd_per_gram: number;
  usd_rates: Record<string, number>;
  source: string;
  fetched_at: string;
}

function fail(key: string, message: string, status: number): Response {
  return new Response(JSON.stringify({ key, error: key, message }), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

async function getJson(url: string): Promise<Record<string, unknown>> {
  const res = await fetch(url, {
    signal: AbortSignal.timeout(FETCH_TIMEOUT_MS),
    headers: { Accept: "application/json" },
  });
  if (!res.ok) throw new Error(`${url} -> ${res.status}`);
  return (await res.json()) as Record<string, unknown>;
}

function positive(v: unknown): number | null {
  const n = typeof v === "number" ? v : Number(v);
  return Number.isFinite(n) && n > 0 ? n : null;
}

async function fetchLivePrices(): Promise<Prices> {
  const [gold, silver, fx] = await Promise.all([
    getJson("https://api.gold-api.com/price/XAU"),
    getJson("https://api.gold-api.com/price/XAG"),
    getJson("https://open.er-api.com/v6/latest/USD"),
  ]);

  const goldOz = positive(gold.price);
  const silverOz = positive(silver.price);
  if (!goldOz || !silverOz) throw new Error("invalid metal prices");
  if (fx.result !== "success" || typeof fx.rates !== "object" || !fx.rates) {
    throw new Error("invalid fx rates");
  }

  const allRates = fx.rates as Record<string, unknown>;
  const usd_rates: Record<string, number> = {};
  for (const c of CURRENCIES) {
    const r = c === "USD" ? 1 : positive(allRates[c]);
    if (!r) throw new Error(`missing fx rate ${c}`);
    usd_rates[c] = r;
  }

  return {
    gold_usd_per_gram: goldOz / GRAMS_PER_TROY_OUNCE,
    silver_usd_per_gram: silverOz / GRAMS_PER_TROY_OUNCE,
    usd_rates,
    source: "gold-api.com + open.er-api.com",
    fetched_at: new Date().toISOString(),
  };
}

function round2(n: number): number {
  return Math.round(n * 100) / 100;
}

function buildBody(p: Prices, stale: boolean) {
  const currencies: Record<string, unknown> = {};
  for (const c of CURRENCIES) {
    const rate = Number(p.usd_rates[c]);
    if (!Number.isFinite(rate) || rate <= 0) continue;
    const gold = Number(p.gold_usd_per_gram) * rate;
    const silver = Number(p.silver_usd_per_gram) * rate;
    currencies[c] = {
      gold_per_gram: round2(gold),
      silver_per_gram: round2(silver),
      nisab_silver: round2(silver * NISAB_SILVER_GRAMS),
      nisab_gold: round2(gold * NISAB_GOLD_GRAMS),
    };
  }
  return {
    updated_at: p.fetched_at,
    stale,
    nisab_silver_grams: NISAB_SILVER_GRAMS,
    nisab_gold_grams: NISAB_GOLD_GRAMS,
    currencies,
  };
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) return fail("unauthorized", "Missing Authorization header", 401);
    const { data: userRes, error: userErr } = await userClient(authHeader).auth.getUser();
    if (userErr || !userRes?.user) return fail("unauthorized", "Invalid session", 401);

    const sb = serviceClient();
    const { data: cached } = await sb
      .from("zakat_metal_prices")
      .select("gold_usd_per_gram, silver_usd_per_gram, usd_rates, source, fetched_at")
      .eq("id", 1)
      .maybeSingle();

    const cachedPrices = cached as Prices | null;
    const fresh = cachedPrices &&
      Date.now() - new Date(cachedPrices.fetched_at).getTime() < CACHE_TTL_MS;
    if (fresh) return jsonResponse(buildBody(cachedPrices!, false));

    try {
      const live = await fetchLivePrices();
      const { error: upErr } = await sb
        .from("zakat_metal_prices")
        .upsert({ id: 1, ...live }, { onConflict: "id" });
      if (upErr) console.error("[zakat-nisab] cache write failed", upErr.message);
      return jsonResponse(buildBody(live, false));
    } catch (e) {
      console.error("[zakat-nisab] live prices failed", String(e));
      if (cachedPrices) return jsonResponse(buildBody(cachedPrices, true));
      return fail("zakat_prices_unavailable", "Metal prices unavailable", 503);
    }
  } catch (err) {
    console.error("[zakat-nisab]", err);
    return fail("internal_error", String(err), 500);
  }
});
