// =============================================================================
// subscription-sync Edge Function (docs/v2_premium/03 §6, 02 R3.6/R3.7)
// -----------------------------------------------------------------------------
// Called by the app after a purchase / restore, on start when the cached
// entitlement is older than 24 h, and when RevenueCat's CustomerInfo changes.
//   * user comes ONLY from the JWT (never from the body)
//   * anonymous sessions → 403 account_required
//   * rate limit: 1 RevenueCat call / 30 s / user (subscriptions.last_synced_at);
//     a too-recent call returns the cached server status
//   * returns { status: <fn_my_premium_status row> }
// JWT-protected (verify_jwt = true).
// =============================================================================

import { corsHeaders } from "../_shared/cors.ts";
import { jsonResponse } from "../_shared/errors.ts";
import { serviceClient, userClient } from "../_shared/supabase.ts";
import { fetchSubscriber, idPrefix, normalize } from "../_shared/revenuecat.ts";

const MIN_INTERVAL_MS = 30_000;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return jsonResponse({ error: "method_not_allowed" }, 405);

  const authHeader = req.headers.get("Authorization");
  const user = userClient(authHeader);
  const { data: auth, error: authErr } = await user.auth.getUser();
  if (authErr || !auth?.user) return jsonResponse({ error: "unauthorized" }, 401);
  if (auth.user.is_anonymous) return jsonResponse({ error: "account_required" }, 403);

  const uid = auth.user.id;
  const admin = serviceClient();

  const status = async () => {
    const { data, error } = await user.rpc("fn_my_premium_status");
    if (error) throw error;
    return Array.isArray(data) ? data[0] ?? null : data;
  };

  try {
    const { data: row } = await admin
      .from("subscriptions")
      .select("last_synced_at")
      .eq("user_id", uid)
      .maybeSingle();
    const last = row?.last_synced_at ? Date.parse(row.last_synced_at as string) : 0;
    if (Date.now() - last < MIN_INTERVAL_MS) {
      return jsonResponse({ status: await status(), cached: true });
    }

    const snap = normalize(await fetchSubscriber(uid), (m) => console.warn(`[subscription-sync] ${idPrefix(uid)} ${m}`));
    const { error } = await admin.rpc("fn_rc_apply_snapshot", {
      p_user: uid,
      p_snap: snap,
      p_event_id: null,
      p_event_type: "SYNC",
    });
    if (error) throw error;

    return jsonResponse({ status: await status() });
  } catch (e) {
    console.error(`[subscription-sync] ${idPrefix(uid)} failed: ${e instanceof Error ? e.message : "error"}`);
    return jsonResponse({ error: "store_sync_failed" }, 502);
  }
});
