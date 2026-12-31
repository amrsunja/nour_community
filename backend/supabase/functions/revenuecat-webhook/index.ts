// =============================================================================
// revenuecat-webhook Edge Function (docs/v2_premium/03 §5, 02 §3)
// -----------------------------------------------------------------------------
// RevenueCat → Supabase. Webhook = TRIGGER, REST = STATE:
//   1. constant-time check of the Authorization header (REVENUECAT_WEBHOOK_AUTH)
//   2. idempotency by event.id (revenuecat_events PK; 23505 → 200 duplicate)
//   3. for every known Nour user the event concerns, fetch the subscriber from
//      the RevenueCat REST API and apply that snapshot (fn_rc_apply_snapshot)
//   4. on failure: delete the event row and answer 500 so RevenueCat retries
// Never builds state from the event payload, so ordering/replays don't matter.
//
// MUST be deployed with --no-verify-jwt (RevenueCat sends no Supabase JWT):
//   supabase functions deploy revenuecat-webhook --no-verify-jwt
// =============================================================================

import { serviceClient } from "../_shared/supabase.ts";
import { jsonResponse } from "../_shared/errors.ts";
import { callInternal } from "../_shared/internal.ts";
import {
  eventUserIds,
  fetchSubscriber,
  idPrefix,
  isValidWebhookAuth,
  normalize,
  sanitizeEvent,
} from "../_shared/revenuecat.ts";

const MAX_USERS_PER_EVENT = 6;

Deno.serve(async (req) => {
  if (req.method !== "POST") return jsonResponse({ error: "method_not_allowed" }, 405);

  // 1. Auth — never log the received header.
  if (!isValidWebhookAuth(req.headers.get("authorization"), Deno.env.get("REVENUECAT_WEBHOOK_AUTH"))) {
    return jsonResponse({ error: "unauthorized" }, 401);
  }

  // deno-lint-ignore no-explicit-any
  let ev: any;
  try {
    ev = (await req.json())?.event;
  } catch {
    return jsonResponse({ error: "bad_request" }, 400);
  }
  if (!ev?.id || !ev?.type) return jsonResponse({ error: "bad_request" }, 400);

  const env = typeof ev.environment === "string" ? ev.environment : null;
  if (ev.type === "TEST") {
    console.log(`[rc-webhook] TEST event ${ev.id} (${env})`);
    return jsonResponse({ ok: true });
  }

  const admin = serviceClient();

  // 2. Idempotency.
  const { error: insErr } = await admin.from("revenuecat_events").insert({
    id: String(ev.id),
    type: String(ev.type),
    app_user_id: typeof ev.app_user_id === "string" ? ev.app_user_id : null,
    environment: env,
    event_at: typeof ev.event_timestamp_ms === "number" ? new Date(ev.event_timestamp_ms).toISOString() : null,
    payload: sanitizeEvent(ev),
  });
  if (insErr) {
    if (insErr.code === "23505") return jsonResponse({ duplicate: true });
    console.error(`[rc-webhook] event insert failed ${ev.id}: ${insErr.code}`);
    return jsonResponse({ error: "db_error" }, 500);
  }

  try {
    // 3. Known Nour users only (R3.4) — never create profiles from webhooks.
    const candidates = eventUserIds(ev);
    let users: string[] = [];
    if (candidates.length > 0) {
      const { data, error } = await admin.from("profiles").select("id").in("id", candidates);
      if (error) throw error;
      users = (data ?? []).map((r) => r.id as string).slice(0, MAX_USERS_PER_EVENT);
    }

    if (users.length === 0) {
      console.log(`[rc-webhook] ${ev.type} ${ev.id} (${env}) no known user (${idPrefix(ev.app_user_id)})`);
      await admin.from("revenuecat_events")
        .update({ processed_at: new Date().toISOString(), error: "no_known_user" })
        .eq("id", ev.id);
      return jsonResponse({ ok: true, ignored: "no_known_user" });
    }

    for (const uid of users) {
      const snap = normalize(await fetchSubscriber(uid), (m) => console.warn(`[rc-webhook] ${idPrefix(uid)} ${m}`));
      const { error } = await admin.rpc("fn_rc_apply_snapshot", {
        p_user: uid,
        p_snap: snap,
        p_event_id: String(ev.id),
        p_event_type: String(ev.type),
      });
      if (error) throw error;
    }

    await admin.from("revenuecat_events")
      .update({ processed_at: new Date().toISOString() })
      .eq("id", ev.id);

    console.log(`[rc-webhook] ${ev.type} ${ev.id} (${env}) applied for ${users.map(idPrefix).join(",")}`);

    // Faster delivery of transactional family pushes written by the snapshot.
    try {
      await callInternal("process-push-outbox", {});
    } catch (_) { /* cron dispatcher will pick them up */ }

    return jsonResponse({ ok: true });
  } catch (e) {
    console.error(`[rc-webhook] ${ev.type} ${ev.id} failed: ${e instanceof Error ? e.message : "error"}`);
    // Let RevenueCat retry (same pattern as stripe-webhook).
    await admin.from("revenuecat_events").delete().eq("id", ev.id);
    return jsonResponse({ error: "processing_failed" }, 500);
  }
});
