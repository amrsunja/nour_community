// =============================================================================
// Shared RevenueCat helpers (docs/v2_premium/03 §4–§6, 02 §3).
// -----------------------------------------------------------------------------
// * fetchSubscriber(): REST v1 GET /subscribers/{app_user_id} with the SECRET
//   key (Supabase secret REVENUECAT_SECRET_API_KEY — never in the app/git).
//   10 s timeout, 2 retries with backoff on 429/5xx/network errors.
// * normalize(): RevenueCat response → the `p_snap` jsonb consumed by
//   public.fn_rc_apply_snapshot. Keep its OUTPUT stable: if the project moves
//   to API v2, adapt the input mapping only.
//   ⚠️ Before go-live, log ONE real sandbox response (no PII) and check the
//   field names below against it (03 §4: "don't guess").
// * timingSafeEqual(): constant-time string comparison for webhook auth.
// * Access is decided by ENTITLEMENTS ('premium', 'family_owner'), never by
//   product ids.
// =============================================================================

const RC_BASE = "https://api.revenuecat.com/v1";

export const ENTITLEMENT_PREMIUM = "premium";
export const ENTITLEMENT_FAMILY_OWNER = "family_owner";

// deno-lint-ignore no-explicit-any
type Any = any;

export interface RcSnapshot {
  premium_expires_at: string | null;
  family_owner_expires_at: string | null;
  product_id: string | null;
  store: string | null;
  environment: "production" | "sandbox";
  period_type: string | null;
  will_renew: boolean | null;
  billing_issue_detected_at: string | null;
  grace_period_expires_at: string | null;
  unsubscribe_detected_at: string | null;
  refunded_at: string | null;
  original_purchase_at: string | null;
  management_url: string | null;
}

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function isUuid(v: unknown): v is string {
  return typeof v === "string" && UUID_RE.test(v);
}

/** First 8 chars only — never log full identities (R3.9). */
export function idPrefix(v: unknown): string {
  return typeof v === "string" ? v.slice(0, 8) : "-";
}

/** Constant-time comparison (length leak only). */
export function timingSafeEqual(a: string | null | undefined, b: string | null | undefined): boolean {
  if (typeof a !== "string" || typeof b !== "string") return false;
  const enc = new TextEncoder();
  const x = enc.encode(a);
  const y = enc.encode(b);
  const len = Math.max(x.length, y.length);
  let diff = x.length ^ y.length;
  for (let i = 0; i < len; i++) {
    diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  }
  return diff === 0;
}

/** Accepts either "Bearer <secret>" or the raw secret as the Authorization header. */
export function isValidWebhookAuth(header: string | null, secret: string | undefined): boolean {
  if (!secret || secret.length < 32 || !header) return false;
  const bearer = timingSafeEqual(header, `Bearer ${secret}`);
  const raw = timingSafeEqual(header, secret);
  return bearer || raw;
}

export class RevenueCatError extends Error {
  constructor(public status: number) {
    super(`rc_${status}`);
    this.name = "RevenueCatError";
  }
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

export async function fetchSubscriber(appUserId: string, fetchImpl: typeof fetch = fetch): Promise<Any> {
  const key = Deno.env.get("REVENUECAT_SECRET_API_KEY");
  if (!key) throw new Error("REVENUECAT_SECRET_API_KEY is not set");

  let lastError: unknown = null;
  for (let attempt = 0; attempt < 3; attempt++) {
    if (attempt > 0) await sleep(400 * 2 ** attempt);
    try {
      const res = await fetchImpl(`${RC_BASE}/subscribers/${encodeURIComponent(appUserId)}`, {
        headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
        signal: AbortSignal.timeout(10_000),
      });
      if (res.ok) return await res.json();
      lastError = new RevenueCatError(res.status);
      if (res.status !== 429 && res.status < 500) break; // 4xx: not retryable
    } catch (e) {
      lastError = e;
    }
  }
  throw lastError ?? new Error("rc_unknown");
}

function iso(v: unknown): string | null {
  if (typeof v !== "string" || v.length === 0) return null;
  const t = Date.parse(v);
  return Number.isNaN(t) ? null : new Date(t).toISOString();
}

function maxIso(a: string | null, b: string | null): string | null {
  if (!a) return b;
  if (!b) return a;
  return Date.parse(a) >= Date.parse(b) ? a : b;
}

/** Subscription details backing an entitlement (handles Play "sub:basePlan"). */
function detailsFor(subs: Record<string, Any>, ent: Any): { id: string | null; d: Any | null } {
  const pid: string | undefined = ent?.product_identifier;
  if (!pid) return { id: null, d: null };
  const plan: string | undefined = ent?.product_plan_identifier;
  const candidates = [plan ? `${pid}:${plan}` : null, pid].filter(Boolean) as string[];
  for (const c of candidates) {
    if (subs[c]) return { id: c, d: subs[c] };
  }
  const prefixed = Object.keys(subs).find((k) => k.startsWith(`${pid}:`));
  if (prefixed) return { id: prefixed, d: subs[prefixed] };
  return { id: candidates[0], d: null };
}

/**
 * End of access for one entitlement (incl. grace), 'infinity' when the
 * entitlement exists with a null expiry, null when absent or family-shared.
 */
function entitlementExpiry(ent: Any, details: Any | null, warn: (m: string) => void): string | null {
  if (!ent) return null;
  if (details?.ownership_type === "FAMILY_SHARED") {
    warn("ignored FAMILY_SHARED subscription (Family Sharing must stay OFF)");
    return null;
  }
  if (ent.expires_date === null || ent.expires_date === undefined) return "infinity";
  return maxIso(iso(ent.expires_date), iso(ent.grace_period_expires_date));
}

export function normalize(body: Any, warn: (m: string) => void = console.warn): RcSnapshot {
  const s = body?.subscriber ?? {};
  const ents: Record<string, Any> = s.entitlements ?? {};
  const subs: Record<string, Any> = s.subscriptions ?? {};

  const premium = ents[ENTITLEMENT_PREMIUM] ?? null;
  const family = ents[ENTITLEMENT_FAMILY_OWNER] ?? null;
  const p = detailsFor(subs, premium);
  const f = detailsFor(subs, family);

  const premiumExpiry = entitlementExpiry(premium, p.d, warn);
  const familyExpiry = entitlementExpiry(family, f.d, warn);
  const d = premiumExpiry ? p.d : null;

  const unsubscribe = iso(d?.unsubscribe_detected_at);
  const refunded = iso(d?.refunded_at);

  return {
    premium_expires_at: premiumExpiry,
    family_owner_expires_at: familyExpiry,
    product_id: premiumExpiry ? p.id : null,
    store: d?.store ?? null,
    environment: d?.is_sandbox === true ? "sandbox" : "production",
    period_type: d?.period_type ?? null,
    will_renew: d ? unsubscribe === null && refunded === null : null,
    billing_issue_detected_at: iso(d?.billing_issues_detected_at),
    grace_period_expires_at: iso(d?.grace_period_expires_date ?? premium?.grace_period_expires_date),
    unsubscribe_detected_at: unsubscribe,
    refunded_at: refunded,
    original_purchase_at: iso(d?.original_purchase_date),
    management_url: typeof s.management_url === "string" ? s.management_url : null,
  };
}

/** Event payload without subscriber attributes (PII) — stored for audit. */
export function sanitizeEvent(ev: Any): Any {
  if (!ev || typeof ev !== "object") return ev;
  const { subscriber_attributes: _attrs, ...rest } = ev;
  return rest;
}

/** Every UUID app user id an event may concern (aliases, transfers). */
export function eventUserIds(ev: Any): string[] {
  const raw: unknown[] = [
    ev?.app_user_id,
    ev?.original_app_user_id,
    ...(Array.isArray(ev?.aliases) ? ev.aliases : []),
    ...(Array.isArray(ev?.transferred_from) ? ev.transferred_from : []),
    ...(Array.isArray(ev?.transferred_to) ? ev.transferred_to : []),
  ];
  return [...new Set(raw.filter(isUuid).map((u) => u.toLowerCase()))];
}
