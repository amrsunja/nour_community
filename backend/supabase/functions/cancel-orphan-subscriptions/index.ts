// =============================================================================
// cancel-orphan-subscriptions Edge Function
// -----------------------------------------------------------------------------
// INTERNAL ONLY (header x-internal-key = INTERNAL_FUNCTIONS_KEY). Triggered by
// pg_cron + pg_net (job `orphan-subscriptions-cancel`) when a deleted account
// left a recurring donation behind.
//   1. claim up to 20 rows (fn_orphan_subscriptions_claim, FOR UPDATE SKIP LOCKED)
//   2. cancel each one in Stripe, then mark it canceled
//   3. a failure stays in the queue and is retried later, without limit
// Deploy with --no-verify-jwt.
// =============================================================================

import { jsonResponse } from "../_shared/errors.ts";
import { cancelOrphanSubscription, type OrphanSubscription } from "../_shared/orphan_subscriptions.ts";
import { timingSafeEqual } from "../_shared/revenuecat.ts";
import { stripeClient } from "../_shared/stripe.ts";
import { serviceClient } from "../_shared/supabase.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return jsonResponse({ error: "method_not_allowed" }, 405);
  const key = Deno.env.get("INTERNAL_FUNCTIONS_KEY");
  if (!key || !timingSafeEqual(req.headers.get("x-internal-key"), key)) {
    return jsonResponse({ error: "unauthorized" }, 401);
  }

  const admin = serviceClient();
  const { data: rows, error } = await admin.rpc("fn_orphan_subscriptions_claim", { p_limit: 20 });
  if (error) {
    console.error(`[orphan-subscriptions] claim failed: ${error.code}`);
    return jsonResponse({ error: "db_error" }, 500);
  }

  let canceled = 0;
  let failed = 0;
  for (const row of (rows ?? []) as OrphanSubscription[]) {
    try {
      await cancelOrphanSubscription(admin, stripeClient(), row);
      canceled++;
    } catch (e) {
      failed++;
      const err = e as { code?: string; message?: string };
      console.error(`[orphan-subscriptions] row ${row.id} still active: ${err?.code ?? err?.message ?? "error"}`);
    }
  }
  return jsonResponse({ claimed: rows?.length ?? 0, canceled, failed });
});
