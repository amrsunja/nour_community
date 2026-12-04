// deno test backend/supabase/functions/_shared/revenuecat_test.ts
// Sanitized fixtures shaped like RevenueCat REST v1 /subscribers responses.
// Replace them with recorded sandbox responses (no PII) before go-live.
import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { eventUserIds, isValidWebhookAuth, normalize, sanitizeEvent, timingSafeEqual } from "./revenuecat.ts";

const FUTURE = "2099-01-01T00:00:00Z";
const PAST = "2020-01-01T00:00:00Z";

// deno-lint-ignore no-explicit-any
function body(ents: Record<string, any>, subs: Record<string, any>, extra: Record<string, any> = {}) {
  return { subscriber: { management_url: "https://apps.apple.com/account/subscriptions", entitlements: ents, subscriptions: subs, ...extra } };
}

const sub = (o: Record<string, unknown> = {}) => ({
  expires_date: FUTURE, period_type: "normal", store: "app_store", is_sandbox: true,
  unsubscribe_detected_at: null, billing_issues_detected_at: null, grace_period_expires_date: null,
  refunded_at: null, original_purchase_date: PAST, ownership_type: "PURCHASED", ...o,
});
const silent = () => {};

Deno.test("trial", () => {
  const s = normalize(body(
    { premium: { expires_date: FUTURE, product_identifier: "nour_premium_annual" } },
    { nour_premium_annual: sub({ period_type: "trial" }) },
  ), silent);
  assertEquals(s.premium_expires_at, new Date(FUTURE).toISOString());
  assertEquals(s.period_type, "trial");
  assertEquals(s.environment, "sandbox");
  assertEquals(s.will_renew, true);
  assertEquals(s.family_owner_expires_at, null);
});

Deno.test("grace period extends access", () => {
  const grace = "2099-02-01T00:00:00Z";
  const s = normalize(body(
    { premium: { expires_date: FUTURE, grace_period_expires_date: grace, product_identifier: "nour_premium_monthly" } },
    { nour_premium_monthly: sub({ billing_issues_detected_at: PAST, grace_period_expires_date: grace }) },
  ), silent);
  assertEquals(s.premium_expires_at, new Date(grace).toISOString());
  assertEquals(s.billing_issue_detected_at, new Date(PAST).toISOString());
});

Deno.test("cancelled → will_renew false", () => {
  const s = normalize(body(
    { premium: { expires_date: FUTURE, product_identifier: "nour_premium_monthly" } },
    { nour_premium_monthly: sub({ unsubscribe_detected_at: PAST }) },
  ), silent);
  assertEquals(s.will_renew, false);
});

Deno.test("refunded / expired entitlement keeps a past expiry", () => {
  const s = normalize(body(
    { premium: { expires_date: PAST, product_identifier: "nour_premium_monthly" } },
    { nour_premium_monthly: sub({ expires_date: PAST, refunded_at: PAST }) },
  ), silent);
  assertEquals(s.premium_expires_at, new Date(PAST).toISOString());
  assertEquals(s.will_renew, false);
});

Deno.test("non-expiring entitlement → infinity", () => {
  const s = normalize(body({ premium: { expires_date: null, product_identifier: "x" } }, {}), silent);
  assertEquals(s.premium_expires_at, "infinity");
});

Deno.test("family owner on Play (subscription:basePlan)", () => {
  const s = normalize(body(
    {
      premium: { expires_date: FUTURE, product_identifier: "nour_family", product_plan_identifier: "annual" },
      family_owner: { expires_date: FUTURE, product_identifier: "nour_family", product_plan_identifier: "annual" },
    },
    { "nour_family:annual": sub({ store: "play_store", is_sandbox: false }) },
  ), silent);
  assertEquals(s.product_id, "nour_family:annual");
  assertEquals(s.family_owner_expires_at, new Date(FUTURE).toISOString());
  assertEquals(s.store, "play_store");
  assertEquals(s.environment, "production");
});

Deno.test("FAMILY_SHARED is ignored", () => {
  let warned = false;
  const s = normalize(body(
    { premium: { expires_date: FUTURE, product_identifier: "nour_premium_annual" } },
    { nour_premium_annual: sub({ ownership_type: "FAMILY_SHARED" }) },
  ), () => { warned = true; });
  assertEquals(s.premium_expires_at, null);
  assertEquals(warned, true);
});

Deno.test("no entitlements → free", () => {
  const s = normalize(body({}, {}), silent);
  assertEquals(s.premium_expires_at, null);
  assertEquals(s.product_id, null);
  assertEquals(s.will_renew, null);
});

Deno.test("unknown product still follows the entitlement", () => {
  const s = normalize(body(
    { premium: { expires_date: FUTURE, product_identifier: "promo_x" } },
    { promo_x: sub() },
  ), silent);
  assertEquals(s.product_id, "promo_x");
  assertEquals(s.premium_expires_at, new Date(FUTURE).toISOString());
});

Deno.test("webhook auth", () => {
  const secret = "s".repeat(40);
  assertEquals(isValidWebhookAuth(null, secret), false);
  assertEquals(isValidWebhookAuth("wrong", secret), false);
  assertEquals(isValidWebhookAuth(secret, secret), true);
  assertEquals(isValidWebhookAuth(`Bearer ${secret}`, secret), true);
  assertEquals(isValidWebhookAuth(secret, "short"), false);
  assertEquals(timingSafeEqual("abc", "abd"), false);
  assertEquals(timingSafeEqual("abc", "abc"), true);
  assertEquals(timingSafeEqual("abc", "abcd"), false);
});

Deno.test("event users and sanitizing", () => {
  const a = "11111111-1111-1111-1111-111111111111";
  const b = "22222222-2222-2222-2222-222222222222";
  const ev = { app_user_id: a, original_app_user_id: "$RCAnonymousID:x", aliases: [a, b], subscriber_attributes: { $email: {} } };
  assertEquals(eventUserIds(ev), [a, b]);
  assertEquals("subscriber_attributes" in sanitizeEvent(ev), false);
});
