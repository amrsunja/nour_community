# Supabase Setup — Nour Community

## 1. Prerequisites

```bash
brew install supabase/tap/supabase   # macOS
# or: npm i -g supabase
supabase --version                    # >= 1.180
```

## 2. Local dev

```bash
cd backend
supabase start                        # boots local Postgres + Studio
supabase db reset                     # applies migrations + seed.sql
```

Studio: http://127.0.0.1:54323 — Inbucket (emails): http://127.0.0.1:54324

## 3. Link to remote project

```bash
cp .env.example .env                  # fill SUPABASE_PROJECT_REF + DB password
supabase link --project-ref $SUPABASE_PROJECT_REF
supabase db push                      # pushes /supabase/migrations to remote
```

## 4. Deploy edge functions

```bash
supabase functions deploy getQuiz --no-verify-jwt=false
supabase functions deploy submitQuiz --no-verify-jwt=false
```

Set OAuth secrets used by `config.toml`:

```bash
supabase secrets set \
  GOOGLE_CLIENT_ID=... GOOGLE_CLIENT_SECRET=... \
  APPLE_CLIENT_ID=...  APPLE_CLIENT_SECRET=...
```

## 5. File layout

```
backend/
├── README.md              ← project spec (source of truth)
├── SETUP.md               ← this file
├── .env.example
├── .gitignore
└── supabase/
    ├── config.toml
    ├── seed.sql
    ├── migrations/
    │   ├── 20260515000000_enums_and_extensions.sql
    │   ├── 20260515000100_profiles.sql
    │   ├── 20260515000200_dhikr.sql
    │   ├── 20260515000300_adhkar.sql
    │   ├── 20260515000400_duas.sql
    │   ├── 20260515000500_hadith.sql
    │   ├── 20260515000600_quiz.sql
    │   ├── 20260515000700_impact_projects.sql
    │   ├── 20260515000800_transactions.sql
    │   ├── 20260515000900_progress.sql
    │   ├── 20260515001000_ajr_streak.sql
    │   ├── 20260515001100_favorites.sql
    │   ├── 20260515001200_storage_buckets.sql
    │   └── 20260515001300_rls_policies.sql
    └── functions/
        ├── _shared/{cors,errors,supabase}.ts
        ├── getQuiz/index.ts
        └── submitQuiz/index.ts
```

## 6. Architecture notes

- **`profiles.id = auth.users.id` (uuid).** Anonymous sign-ins create an auth row → `handle_new_auth_user` trigger seeds the profile + per-user progress rows.
- **Linking anon → email/google/apple**: use `supabase.auth.linkIdentity()` from Flutter — `profiles` row stays the same (same `auth.uid()`).
- **Ajr accounting**: never insert into `ajr_log` from the client. All sources go through DB triggers (`fn_dhikr_progress_after_change`) or edge functions (`submitQuiz`) running as service role. Profile `earned_ajr_count` is maintained by `fn_apply_ajr_to_profile`.
- **Daily streak**: call the SECURITY DEFINER function `fn_mark_daily_activity(user_id, 'dhikr' | 'quick_action')`. The dhikr-completion path already calls it automatically; ayah/dua opens call it explicitly from the Flutter client (`supabase.rpc('fn_mark_daily_activity', {...})`).
- **`likes_count`** on duas/adhkars/hadiths is maintained by triggers on the `favorite_*` tables. Don't update it manually.
- **Quiz answers** are scored server-side in `submitQuiz`. `correct_option_index` is fetched only with service role — the catalog RLS policy returns the column but the Flutter client should always go through the edge function for both fetching and submitting.
- **Catalog admin writes**: set `profiles.is_admin = true` for an admin account; the `public.is_admin()` helper drives all admin-write RLS.
- **Currency**: all monetary amounts are `numeric(12,2)` with a `currency_type` enum defaulting to `EUR`.

## 7. Useful RPC calls from Flutter

```dart
// Mark today's quick-action (ayah/dua opened, quiz played)
await supabase.rpc('fn_mark_daily_activity',
    params: {'p_user_id': supabase.auth.currentUser!.id, 'p_mark': 'quick_action'});

// Reset stale streaks (idempotent — also schedulable via pg_cron)
await supabase.rpc('fn_reset_stale_streaks');

// Fetch today's quiz
final res = await supabase.functions.invoke('getQuiz');

// Submit quiz
final res = await supabase.functions.invoke('submitQuiz',
    body: {'answers': [{'question_id': 1, 'selected_option_index': 3}]});
```

## 8. Premium & Family (docs/v2_premium)

Deploy in this order (07 §5). Flags `premium_enabled` / `family_enabled` stay **false** until testers have the new build.

1. Secrets (never in git or the app):
   ```bash
   supabase secrets set REVENUECAT_SECRET_API_KEY=sk_xxx REVENUECAT_WEBHOOK_AUTH=$(openssl rand -hex 32)
   # INTERNAL_FUNCTIONS_KEY and FCM_* already exist (send-push).
   ```
2. Migrations (P0 first, they are timestamp-ordered): `supabase db push`
3. Functions:
   ```bash
   supabase functions deploy revenuecat-webhook --no-verify-jwt
   supabase functions deploy subscription-sync
   supabase functions deploy process-push-outbox --no-verify-jwt
   supabase functions deploy send-push --no-verify-jwt   # new family kinds + preferences
   ```
4. Vault secrets used by the `push-outbox-dispatch` cron (SQL editor, per environment):
   ```sql
   select vault.create_secret('https://<project-ref>.supabase.co/functions/v1', 'project_functions_url');
   select vault.create_secret('<INTERNAL_FUNCTIONS_KEY value>', 'internal_functions_key');
   ```
   Enable `pg_cron` and `pg_net` (Dashboard → Database → Extensions) before pushing the migrations,
   otherwise schedule the jobs manually (see the notices printed by the migrations):
   `push-outbox-dispatch` (every minute), `push-outbox-cleanup`, `premium-refresh-expired` (*/15),
   `revenuecat-events-retention`, `family-goals-expire` (*/30).
5. RevenueCat dashboard → Integrations → Webhooks: URL `https://<ref>.supabase.co/functions/v1/revenuecat-webhook`,
   Authorization header = the `REVENUECAT_WEBHOOK_AUTH` value, sandbox + production events.
   "Send test event" must return 200. Restore behavior: **Keep with original App User ID**.
6. Before go-live, log ONE sandbox `GET /v1/subscribers/{uid}` response (no PII) and compare it with
   `functions/_shared/revenuecat.ts` `normalize()` (03 §4).

Tests: `supabase test db` (pgTAP files in `supabase/tests/`), `deno test supabase/functions/_shared/`,
and the concurrency script `supabase/tests/concurrency/family_join_race.ts` (usage in its header).
Monitoring queries: `docs/v2_premium/ops_queries.sql`.

## 9. Sign in with Apple revocation (account deletion)

Apple asks apps with Sign in with Apple to revoke the user's tokens when the account is deleted.
On iOS the app asks Apple for a fresh single-use code right before `delete_account()` and sends it to
`revoke-apple-token`, which exchanges and revokes it. No Apple token is ever stored. If this fails
(sheet dismissed, Android, Apple unreachable, secrets missing), the account is **still deleted** and the
app tells the user to remove Nour on account.apple.com.

1. Apple Developer → Certificates, IDs & Profiles → Keys: use the existing key with "Sign in with Apple"
   enabled for the app's bundle id, or create one. The `.p8` file can be downloaded only once.
2. Secrets (the key is read from the file, so it never appears in the shell history):
   ```bash
   supabase secrets set APPLE_SIGN_IN_CLIENT_ID=<ios bundle id> APPLE_SIGN_IN_TEAM_ID=<team id> APPLE_SIGN_IN_KEY_ID=<key id>
   supabase secrets set APPLE_SIGN_IN_PRIVATE_KEY="$(cat /path/to/AuthKey_<key id>.p8)"
   ```
3. `supabase functions deploy revoke-apple-token` (before releasing the app version that calls it).
4. Test on a **real iPhone** (Apple's credential state is not reliable on the simulator): sign in with Apple,
   delete the account, confirm the Apple sheet. Nour must disappear from iPhone Settings → your name →
   Sign in with Apple, and the next sign in must offer to share the name and email again.
   Then repeat and dismiss the Apple sheet: the account must still be deleted, with the account.apple.com hint.

Logs: `[revoke-apple-token] <uid prefix> failed: <key>`. `apple_not_configured` names the missing secret;
`apple_code_rejected (400 invalid_client)` means a wrong team id, key id, key or client id.

## 10. Account deletion for users with donations

`delete_account()` keeps the accounting rows (`transactions`, `donation_subscriptions`, `payouts`) and the issued
mosque receipts, with `user_id` / `created_by` set to null. A recurring donation left without a user is cancelled
**immediately** in Stripe by `cancel-orphan-subscriptions`, called every 5 minutes by the
`orphan-subscriptions-cancel` cron job while there is something to cancel. A failure is retried without limit.

Deploy in this order. Once the migration is live, donors can delete their account, so the job must be ready to stop
their recurring donations:

1. The cancelling function (nothing calls it before the migration):
   ```bash
   supabase functions deploy cancel-orphan-subscriptions --no-verify-jwt
   ```
2. Check that `pg_cron` and `pg_net` are enabled and that the Vault secrets of §8.4 exist.
3. `supabase db push`
4. The functions that use the new columns or the shared invoice code:
   ```bash
   supabase functions deploy generate-mosque-receipt confirm-payment confirm-mosque-payment
   supabase functions deploy stripe-webhook stripe-connect-webhook --no-verify-jwt
   ```

Monitoring: recurring donations of deleted accounts that are still running in Stripe. Rows disappear within about
5 minutes. `orphan_cancel_attempts` above 1, or a row that stays with 0, needs a look (function logs, cron job):

```sql
select id, status, orphan_cancel_attempts, orphan_cancel_tried_at from public.donation_subscriptions
 where user_id is null and status <> 'canceled' and stripe_subscription_id is not null;
```
