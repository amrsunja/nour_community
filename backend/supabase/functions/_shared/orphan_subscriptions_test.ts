// deno test backend/supabase/functions/_shared/orphan_subscriptions_test.ts
// Fake Stripe and database: nothing leaves the machine.
import { assertEquals, assertRejects } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { cancelOrphanSubscription } from "./orphan_subscriptions.ts";
import { recordInvoiceTransaction } from "./invoice.ts";

// deno-lint-ignore no-explicit-any
type Any = any;

class StripeFailure extends Error {
  constructor(public code: string) {
    super(code);
  }
}

function fakeStripe(o: { status?: string; retrieveError?: string; cancelError?: string } = {}) {
  const calls: unknown[] = [];
  const stripe = {
    subscriptions: {
      retrieve: (id: string, _p: unknown, opts: unknown) => {
        calls.push(["retrieve", id, opts]);
        if (o.retrieveError) return Promise.reject(new StripeFailure(o.retrieveError));
        return Promise.resolve({ id, status: o.status ?? "active" });
      },
      cancel: (id: string, _p: unknown, opts: unknown) => {
        calls.push(["cancel", id, opts]);
        return o.cancelError ? Promise.reject(new StripeFailure(o.cancelError)) : Promise.resolve({ id });
      },
    },
  } as Any;
  return { stripe, calls };
}

/** Minimal supabase-js query builder: records writes, answers `rows[table]`. */
function fakeAdmin(rows: Record<string, Any> = {}, updateError: Any = null) {
  const writes: Any[] = [];
  const admin = {
    from: (table: string) => {
      let write: Any = null;
      let eq: Any[] = [];
      const result = () => ({ data: write ? null : rows[table] ?? null, error: write ? updateError : null });
      const q: Any = {
        select: () => q,
        eq: (c: string, v: unknown) => (eq.push([c, v]), q),
        neq: () => q,
        maybeSingle: () => Promise.resolve(result()),
        update: (patch: Any) => (write = { table, op: "update", patch, eq }, writes.push(write), q),
        insert: (row: Any) => (write = { table, op: "insert", row }, writes.push(write), q),
        then: (ok: Any, ko: Any) => Promise.resolve(result()).then(ok, ko),
      };
      return q;
    },
  } as Any;
  return { admin, writes };
}

const impact = { id: 1, stripe_subscription_id: "sub_1", stripe_account_id: null };

Deno.test("cancels in Stripe, then marks the row", async () => {
  const { stripe, calls } = fakeStripe();
  const { admin, writes } = fakeAdmin();
  await cancelOrphanSubscription(admin, stripe, impact);
  assertEquals(calls, [["retrieve", "sub_1", undefined], ["cancel", "sub_1", undefined]]);
  assertEquals(writes[0].patch.status, "canceled");
  assertEquals(writes[0].eq, [["id", 1]]);
});

Deno.test("mosque donations are cancelled on the connected account", async () => {
  const { stripe, calls } = fakeStripe();
  await cancelOrphanSubscription(fakeAdmin().admin, stripe, { ...impact, stripe_account_id: "acct_1" });
  assertEquals(calls, [
    ["retrieve", "sub_1", { stripeAccount: "acct_1" }],
    ["cancel", "sub_1", { stripeAccount: "acct_1" }],
  ]);
});

Deno.test("already ended in Stripe: only the row is updated", async () => {
  const { stripe, calls } = fakeStripe({ status: "canceled" });
  const { admin, writes } = fakeAdmin();
  await cancelOrphanSubscription(admin, stripe, impact);
  assertEquals(calls.length, 1);
  assertEquals(writes.length, 1);
});

Deno.test("a failure never marks the row as canceled", async () => {
  for (const o of [{ retrieveError: "resource_missing" }, { cancelError: "api_connection_error" }]) {
    const { admin, writes } = fakeAdmin();
    await assertRejects(() => cancelOrphanSubscription(admin, fakeStripe(o).stripe, impact), Error);
    assertEquals(writes, []);
  }
});

Deno.test("a database error is reported, the row stays in the queue", async () => {
  const { admin } = fakeAdmin({}, { code: "57014" });
  await assertRejects(() => cancelOrphanSubscription(admin, fakeStripe().stripe, impact), Error);
});

// ── invoice writer: safety net ───────────────────────────────────────────────
const invoice = { id: "in_1", status: "paid", amount_paid: 1000, subscription: "sub_1" } as Any;
const subRow = (user_id: string | null) => ({
  id: 1, user_id, mosque_id: 7, mosque_campaign_id: null, type: "mosque_sadaqa", amount: 10, currency: "EUR",
  stripe_account_id: "acct_1", stripe_subscription_id: "sub_1",
});

Deno.test("invoice of a deleted donor: booked, then the subscription is stopped", async () => {
  const { stripe, calls } = fakeStripe();
  const { admin, writes } = fakeAdmin({ donation_subscriptions: subRow(null) });
  assertEquals(await recordInvoiceTransaction({ admin, stripe, inv: invoice }), "recorded");
  assertEquals(writes.find((w) => w.op === "insert").row.user_id, null);
  assertEquals(calls.map((c) => (c as Any)[0]), ["retrieve", "cancel"]);
});

Deno.test("invoice of a deleted donor: stays booked when Stripe can't cancel", async () => {
  const { stripe } = fakeStripe({ cancelError: "api_error" });
  const { admin } = fakeAdmin({ donation_subscriptions: subRow(null) });
  assertEquals(await recordInvoiceTransaction({ admin, stripe, inv: invoice }), "recorded");
});

Deno.test("invoice of a living donor: the subscription is left alone", async () => {
  const { stripe, calls } = fakeStripe();
  const { admin } = fakeAdmin({ donation_subscriptions: subRow("e0000000-0000-4000-8000-000000000001") });
  assertEquals(await recordInvoiceTransaction({ admin, stripe, inv: invoice }), "recorded");
  assertEquals(calls, []);
});
