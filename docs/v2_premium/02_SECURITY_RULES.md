# 02 — Security Rules (non-negotiable)

These rules apply to **every** line written for this scope. When a rule and a shortcut conflict, the rule wins. If a rule is impossible to follow, stop and ask instead of working around it.

---

## 1. Trust model

| Actor | Trusted for |
|---|---|
| **Supabase Postgres** (SQL functions, RLS, triggers) | Truth. Entitlements, group membership, seat limits, leaderboard numbers. |
| **Edge functions** (service role) | Talking to RevenueCat and FCM, receiving webhooks. They never hold business rules that SQL can hold. |
| **RevenueCat** | Truth about **store purchases** (receipt validation). It does *not* know about family groups. |
| **The app** | **Nothing.** It displays state and asks the server. Any value it sends can be forged: product IDs, prices, ajr amounts, dates, user IDs, "isPremium" flags. |

Consequences:
1. **The app never writes entitlement, subscription, family membership or ajr rows directly.** RLS forbids it, and only SECURITY DEFINER functions or the service role write them.
2. **The app's local Premium state is a cache for display only.** Anything that is stored on, or computed by, our backend must be re-checked server-side with `public.fn_is_premium(auth.uid())`.
3. **Purchases are only recognised through RevenueCat → server.** The app's purchase callback means "ask the server to sync", never "unlock".

---

## 2. Database rules

- **R2.1** RLS enabled on every new table. A table without policies is service-role only. That is the default for `revenuecat_events`, `push_outbox` and `family_join_attempts`.
- **R2.2** Subscription and family tables get **no INSERT/UPDATE/DELETE policies for `authenticated`**. Mutations go through RPCs.
- **R2.3** Every SECURITY DEFINER function must:
  - set `search_path` (`set search_path = public`);
  - schema-qualify every table (`public.x`);
  - check `auth.uid() is not null` when it is client-callable;
  - `revoke all ... from public, anon` and then grant explicitly (`authenticated` or `service_role`).
- **R2.4** Client-callable RPCs **never take a target `user_id`** for self actions. When a target user is needed (for example, an owner removing a member), the function must verify the caller's right over that target (`caller is owner of target's group`).
- **R2.5** Supabase grants new functions to `PUBLIC` by default. Each migration that creates a function ends with its `revoke`/`grant` lines. Review with:
  ```sql
  select p.proname, p.proacl from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and (p.proname like 'fn\_%family%' or p.proname like 'fn\_%premium%' or p.proname like 'fn\_%subscription%');
  ```
- **R2.6** Concurrency: seat limits and "one group per user" are enforced by **constraints + row locks**, not by "check then insert" from the client:
  - a `unique` index on `family_members(user_id)`;
  - `select ... for update` on the `family_groups` row inside the join function;
  - a trigger that re-checks the seat count (defense in depth).
- **R2.7** Columns that only the server may change (for example `profiles.onboarding_paywall_seen_at`, if added) are protected by a BEFORE UPDATE guard trigger using `public.is_trusted_context()`. Copy the pattern of `fn_protect_account_type`.
- **R2.8** Time-based entitlement is evaluated **at read time** (`expires_at > now()`), never by a flag that a cron job must flip. A missed cron must never extend Premium.
- **R2.9** Don't repeat the `on delete restrict` mistake (see `transactions` versus `delete_account()`). Subscription and family tables use `on delete cascade` to `profiles`, except audit logs. Audit logs (`revenuecat_events`) store `app_user_id text` with **no FK**, so deleting an account never fails.

## 3. Edge function rules

- **R3.1 RevenueCat webhook auth.** RevenueCat sends the `Authorization` header value configured in its dashboard. Compare it with the secret `REVENUECAT_WEBHOOK_AUTH` using a **constant-time comparison**. On mismatch, return **401** and do nothing else. Never log the received header.
- **R3.2** Webhooks are **idempotent** by `event.id` (primary key insert; `23505` means already processed, return 200).
- **R3.3** Webhooks **don't trust event ordering or payload state**. Treat each event as a *trigger*: fetch the current customer state from the RevenueCat REST API and write that snapshot (see 03 §5). This removes out-of-order and replay problems.
- **R3.4** Validate the `app_user_id` format (UUID) and that `public.profiles` has the id. Log and acknowledge (200) anything else, such as `$RCAnonymousID:*` or unknown ids. Never create profiles from webhooks.
- **R3.5** Secrets live only in Supabase function secrets: `REVENUECAT_SECRET_API_KEY` (`sk_...`), `REVENUECAT_WEBHOOK_AUTH`, `INTERNAL_FUNCTIONS_KEY`, `FCM_*`. **Never** put them in the app, in `.env`, in git or in logs.
- **R3.6** JWT-protected functions (`subscription-sync`) take the user **only from the JWT**, never from the body.
- **R3.7** Rate limits:
  - `subscription-sync`: max 1 call / 30 s per user. Store the time in `subscriptions.last_synced_at` and return the cached state if it's too recent.
  - Family join attempts: see 05 §5.4.
- **R3.8** Errors returned to the client are stable keys (`{ "error": "family_full" }`), never stack traces or SQL messages.
- **R3.9** Minimal logging: event id, type, environment, app_user_id prefix (first 8 chars). Never log subscriber attributes, emails, prices together with an identity, or full payloads in production.

## 4. App rules

- **R4.1** Only the RevenueCat **public** SDK keys (`appl_...`, `goog_...`) are in the app.
- **R4.2** Configure RevenueCat **after** the Supabase session exists, with `appUserID = supabaseClient.auth.currentUser!.id`. On account switch, call `Purchases.logIn(newUid)`; on sign-out, call `Purchases.logOut()` (catch the error RevenueCat throws when the current user is already anonymous).
- **R4.3** Anonymous users (`authSessionProvider.isAnonymous == true`) can't purchase or join a family. The paywall first opens the existing sign-in flow (email, Apple, Google). The account link keeps the same `auth.uid()`, so nothing is lost.
- **R4.4** After any purchase or restore success, call `subscription-sync`. Show Premium **only after the server confirms**, with a short optimistic "Activating…" state of at most 10 s, then fall back to polling and realtime.
- **R4.5** Never show hardcoded prices or trial durations. Use the `StoreProduct` from RevenueCat (`priceString`, `introductoryPrice`), and show trial text only when the product actually has an eligible intro offer.
- **R4.6** Deep links and invite codes are **untrusted input**. Validate the format (regex) before any network call, never auto-execute a destructive action from a link, and always show a confirmation screen ("Join Karim's family?").
- **R4.7** No PII in analytics: no emails, names or invite codes in event params.
- **R4.8** The Premium cache in the app (if persisted for offline use) stores only `{isPremium, source, expiresAt, fetchedAt}`. It is never authoritative for server data.

## 5. Privacy rules (Family)

- **R5.1** Family RPCs return a **whitelist**: `user_id`, display name (`profiles.name`), avatar, streak, ajr aggregates, today's activity booleans, role and joined date.
- **R5.2** **Never** expose emails, auth providers, journal, personal duas, favorites, donations, mosque data or exact activity timestamps to other members.
- **R5.3** A user only sees data of the **group they currently belong to**. Leaving a group removes access immediately: the RPCs check membership at call time.
- **R5.4** The leaderboard is visible only to members of that group. There is no cross-family ranking and no public endpoint.
- **R5.5** The `/f/{code}` web page shows **no** family or owner data. It displays only the code itself and store links.

## 6. P0 — security prerequisites (must ship before the family leaderboard)

The family top 5 ranks members by ajr. Today, ajr can be inflated by any client. These holes must be fixed first, in the migration `20261110000000_premium_p0_ajr_hardening.sql` (or the next free timestamp).

| # | Hole (file) | Fix |
|---|---|---|
| P0.1 | `fn_award_daily_ayah_ajr(p_ajr)` and `fn_award_daily_dua_ajr(p_ajr)` (`20260604020000_profile_timezone_server_day.sql`) accept any positive `p_ajr`. | Keep the signatures (old app versions call them) but **ignore `p_ajr`**: use the server constant `5`. |
| P0.2 | `fn_award_dua_ajr(p_dua_id, p_ajr)` and `fn_award_hadith_ajr(p_hadith_id, p_ajr)` use `coalesce(p_ajr, catalog.ajr, 5)`, so the client value wins. When the catalog row is missing they still insert, which allows farming with fake ids. | Ignore `p_ajr`. Use `coalesce(catalog.ajr, 5)`. If the catalog row **doesn't exist**, raise `not_found` and insert nothing. |
| P0.3 | `fn_mark_daily_activity(p_user_id, p_mark, p_day)` is SECURITY DEFINER, takes any user id and was never revoked from PUBLIC. | `revoke all on function public.fn_mark_daily_activity(uuid, text, date) from public, anon, authenticated; grant execute ... to service_role;`. The app doesn't call it directly. `submitQuiz` calls it with the service role, and the internal SECURITY DEFINER callers run as the owner, so they keep working. |
| P0.4 | `dhikr_progress` is client-writable (self insert and update, upsert from `features/dhikr/data/datasources/dhikr_remote_datasource.dart`): `current_count` is unbounded and `progress_date` is the **device's** date string. The trigger `fn_dhikr_progress_after_change` turns the count into `ajr_log` rows. | Add a BEFORE INSERT OR UPDATE trigger (skip it when `is_trusted_context()`) that: (a) rejects a `progress_date` outside `[fn_local_date(user_id) - 1, fn_local_date(user_id) + 1]` (±1 day tolerates timezone drift between the device and the stored offset), raising `invalid_progress_date`; (b) clamps `current_count` to `min_count * 100` per dhikr per day (≈ 3,300 for a 33-count dhikr), a value tunable in `app_config` key `dhikr_daily_cap_multiplier`. **Do not reject decreases:** the app has a "reset" button, and the ajr trigger is already reset-safe because it compares against rows already logged. |
| P0.5 | Existing inflated data. | Don't rewrite history. The leaderboard "all time" filter uses `ajr_log` totals since the **member joined the family** (see 05 §8), so pre-existing anomalies don't distort the family ranking. Add an admin query in the PR description to list the users with `sum(earned_ajr)` > 99th percentile, for manual review. |

Verify each point with an SQL test script (see 07 §2). For example, as an authenticated user, calling `fn_award_daily_ayah_ajr(100000)` must insert 5 ajr.

## 7. Store and abuse rules

- **R7.1** Apple Family Sharing is **OFF** on all products (irreversible once enabled).
- **R7.2** RevenueCat project setting "Restore behavior" = **Keep with original App User ID** (decision O3). A restore on a different Nour account fails with a clear message: "This purchase belongs to another Nour account. Sign in with that account."
- **R7.3** Seat churn limit: a group can accept at most **8 joins per rolling 365 days** (app_config `family_max_joins_per_year`). This blocks reselling seats.
- **R7.4** Sandbox purchases: App Review tests **production builds with sandbox purchases**, so sandbox purchases **must** grant Premium in production. Store `environment` on every row and exclude sandbox from business analytics.
- **R7.5** Refunds (RevenueCat `CANCELLATION` with `cancel_reason = CUSTOMER_SUPPORT`) revoke access immediately: the next REST fetch returns an expired entitlement, and the snapshot follows it.

## 8. Account deletion

- **R8.1** `delete_account()` must keep working. All new tables cascade from `profiles`, except the `revenuecat_events` audit log, which has no FK.
- **R8.2** If the user has an active store subscription, the delete-account screen shows: "Your App Store / Google Play subscription is not cancelled automatically", with a "Manage subscription" button (RevenueCat `CustomerInfo.managementURL`). Apple requires this.
- **R8.3** If the user is a **family owner**, deletion dissolves the group (cascade). Members are notified by a push (`family_dissolved`) sent from the delete path: a SQL trigger writes to `push_outbox` (see 05 §10).
- **R8.4** Optional, recommended: after deletion, an edge function calls RevenueCat `DELETE /v1/subscribers/{app_user_id}` for GDPR erasure on RevenueCat's side.

## 9. PR security checklist (copy into every PR description)

```
Security checklist (docs/v2_premium/02_SECURITY_RULES.md)
- [ ] RLS enabled on every new table; no client write policies on subscription/family tables
- [ ] Every new SECURITY DEFINER fn: search_path set, auth.uid() checked, revoke from public/anon, explicit grant
- [ ] No client-supplied user_id / ajr / price / product used as truth
- [ ] Webhook: constant-time auth, idempotent by event.id, state fetched from RevenueCat REST
- [ ] No secrets in app/.env/git/logs; only appl_/goog_ public keys in app
- [ ] Family RPCs return whitelisted columns only; membership checked at call time
- [ ] Concurrency: constraints + row locks for seats / one-group-per-user
- [ ] Errors returned as stable keys; mapped to ApiErrorKey + 11 ARBs
- [ ] Account deletion still works (tested)
```
