// =============================================================================
// Recurring donations whose owner deleted their account.
// -----------------------------------------------------------------------------
// delete_account() leaves the donation_subscriptions row with user_id = null.
// Nobody can stop it from the app any more, so the server does it, at once: the
// next charge must never happen. Used by cancel-orphan-subscriptions (queue)
// and by the invoice writer (safety net if the cron job is not running).
// =============================================================================

import type Stripe from "npm:stripe@16.12.0";

// deno-lint-ignore no-explicit-any
type Any = any;

export interface OrphanSubscription {
  id: number;
  stripe_subscription_id: string;
  /** Connected account of a mosque donation, null for impact projects. */
  stripe_account_id: string | null;
}

const ENDED = ["canceled", "incomplete_expired"];

/**
 * Cancels the subscription in Stripe, then marks the row. Throws on any
 * failure, and the row stays in the queue.
 *
 * It reads the state first because Stripe answers `resource_missing` when
 * cancelling both an already canceled subscription and an unknown one (wrong
 * key or account). Only the first may be marked as canceled.
 */
export async function cancelOrphanSubscription(admin: Any, stripe: Stripe, sub: OrphanSubscription): Promise<void> {
  const opts = sub.stripe_account_id ? { stripeAccount: sub.stripe_account_id } : undefined;
  const current = await stripe.subscriptions.retrieve(sub.stripe_subscription_id, undefined, opts);
  if (!ENDED.includes(current.status)) {
    await stripe.subscriptions.cancel(sub.stripe_subscription_id, undefined, opts);
  }

  const { error } = await admin
    .from("donation_subscriptions")
    .update({ status: "canceled", canceled_at: new Date().toISOString(), cancel_at_period_end: false })
    .eq("id", sub.id);
  if (error) throw new Error(`db_${error.code}`);
}
