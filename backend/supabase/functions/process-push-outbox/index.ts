// =============================================================================
// process-push-outbox Edge Function (docs/v2_premium/05 §10.2)
// -----------------------------------------------------------------------------
// INTERNAL ONLY (header x-internal-key = INTERNAL_FUNCTIONS_KEY). Triggered
// every minute by pg_cron + pg_net, and right after a RevenueCat webhook.
//   1. claim up to 50 rows (fn_push_outbox_claim, FOR UPDATE SKIP LOCKED)
//   2. render each row per recipient language (latest device_tokens.locale)
//   3. call send-push once per language group (preferences filtered there)
//   4. mark sent, or back to pending / failed after 5 attempts
// Deploy with --no-verify-jwt.
// =============================================================================

import { serviceClient } from "../_shared/supabase.ts";
import { jsonResponse } from "../_shared/errors.ts";
import { callInternal } from "../_shared/internal.ts";
import { timingSafeEqual } from "../_shared/revenuecat.ts";
import { type Lang, render, toLang } from "../_shared/push_templates.ts";

interface OutboxRow {
  id: number;
  kind: string;
  user_ids: string[];
  template: string;
  params: Record<string, unknown>;
  link: string | null;
  collapse_key: string | null;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return jsonResponse({ error: "method_not_allowed" }, 405);
  const key = Deno.env.get("INTERNAL_FUNCTIONS_KEY");
  if (!key || !timingSafeEqual(req.headers.get("x-internal-key"), key)) {
    return jsonResponse({ error: "unauthorized" }, 401);
  }

  const admin = serviceClient();
  const { data: rows, error } = await admin.rpc("fn_push_outbox_claim", { p_limit: 50 });
  if (error) {
    console.error(`[push-outbox] claim failed: ${error.code}`);
    return jsonResponse({ error: "db_error" }, 500);
  }

  let sent = 0;
  let failed = 0;
  for (const row of (rows ?? []) as OutboxRow[]) {
    try {
      await dispatch(admin, row);
      await admin.rpc("fn_push_outbox_finish", { p_id: row.id, p_ok: true, p_error: null });
      sent++;
    } catch (e) {
      failed++;
      const msg = e instanceof Error ? e.message : "dispatch_failed";
      console.error(`[push-outbox] row ${row.id} (${row.template}) failed: ${msg}`);
      await admin.rpc("fn_push_outbox_finish", { p_id: row.id, p_ok: false, p_error: msg });
    }
  }
  return jsonResponse({ claimed: rows?.length ?? 0, sent, failed });
});

// deno-lint-ignore no-explicit-any
async function dispatch(admin: any, row: OutboxRow): Promise<void> {
  const userIds = [...new Set(row.user_ids ?? [])];
  if (userIds.length === 0) return;

  // Latest locale per recipient.
  const { data: tokens, error } = await admin
    .from("device_tokens")
    .select("user_id, locale, last_seen_at")
    .in("user_id", userIds)
    .order("last_seen_at", { ascending: false });
  if (error) throw new Error(`tokens_${error.code}`);

  const langOf = new Map<string, Lang>();
  for (const t of tokens ?? []) {
    if (!langOf.has(t.user_id)) langOf.set(t.user_id, toLang(t.locale));
  }

  const groups = new Map<Lang, string[]>();
  for (const uid of userIds) {
    if (!langOf.has(uid)) continue; // no device → nothing to send
    const lang = langOf.get(uid)!;
    groups.set(lang, [...(groups.get(lang) ?? []), uid]);
  }

  for (const [lang, ids] of groups) {
    const msg = render(row.template, lang, row.params ?? {});
    if (!msg) throw new Error(`unknown_template_${row.template}`);
    const res = await callInternal("send-push", {
      kind: row.kind,
      title: msg.title,
      body: msg.body,
      data: { link: row.link ?? "" },
      userIds: ids,
      collapseKey: row.collapse_key ?? undefined,
    });
    if (!res.ok) throw new Error(`send_push_${res.status}`);
  }
}
