# 07 — Testing, Store Review, Release & Monitoring

Phase **P8**, but tests are written **in each phase**, not at the end.

---

## 1. Environments

| Layer | Dev / test | Production |
|---|---|---|
| Supabase | Local (`supabase start`, `supabase db reset`). A separate **staging project** is recommended for device tests with real webhooks. | Production project |
| RevenueCat | Same project. Sandbox events are flagged `environment = SANDBOX`. | Same project |
| Stores | iOS: StoreKit configuration file (Xcode, simulator), then Sandbox testers (TestFlight). Android: license testers + internal testing track. | Live |
| Flags | `app_config`: `premium_enabled`, `family_enabled`, `onboarding_paywall_enabled` | Off until launch (§6) |

Secrets to set in every Supabase environment (`supabase secrets set`), documented in `backend/.env.example`: `REVENUECAT_SECRET_API_KEY`, `REVENUECAT_WEBHOOK_AUTH`. `INTERNAL_FUNCTIONS_KEY` and the `FCM_*` secrets already exist.
Vault secrets (manual, per environment): `internal_functions_key`, `project_functions_url`.

## 2. Automated tests (new; the repo has none today)

### 2.1 Database: pgTAP (`backend/supabase/tests/*.test.sql`, run with `supabase test db`)

Write a helper that impersonates users: `set local role authenticated; set local request.jwt.claims = '{"sub":"<uuid>","role":"authenticated","is_anonymous":false}';`.

| File | Must prove |
|---|---|
| `p0_ajr_hardening.test.sql` | `fn_award_daily_ayah_ajr(100000)` inserts 5; `fn_award_dua_ajr(<missing id>, 999)` raises and inserts nothing; `authenticated` can't execute `fn_mark_daily_activity`; a `dhikr_progress` count of 10⁶ is clamped; a `progress_date` 10 days ago is rejected. |
| `premium_entitlement.test.sql` | `fn_is_premium` false/true around `premium_expires_at`; grace is honoured; `fn_current_user_is_premium()` only reflects the caller; `authenticated` can't execute `fn_is_premium(uuid)` or `fn_rc_apply_snapshot`; `authenticated` can't insert or update `subscriptions` or `user_entitlements`. |
| `family_membership.test.sql` | create invite → join → member premium; leave → not premium; full group → `family_full`; second group → `already_in_family`; expired → `invite_expired`; rate limit after 5 failures; churn limit; owner expiry → members not premium; owner can't leave; remove/dissolve; account deletion of the owner and of a member. |
| `family_privacy.test.sql` | Non-members get nothing from `fn_family_overview` / `fn_family_leaderboard`; the result columns equal the whitelist. |
| `family_leaderboard.test.sql` | Seeded `ajr_log` across two timezones and period edges (Sunday 23:59 / Monday 00:00 local) → expected sums and ranks; "all" counts only since `joined_at`. |
| `family_goals.test.sql` | Activity increments progress; per-day kinds count once per user per day; milestones are inserted once; outbox rows created; a broken goal never fails the ajr insert. |

### 2.2 Concurrency (script, `backend/supabase/tests/concurrency/family_join_race.ts`, Deno)

- Fire 10 parallel `fn_family_join` calls with 10 valid codes for a group that has **1** free seat → exactly 1 success.
- Fire 2 parallel joins of the **same user** into two groups → exactly 1 success.

### 2.3 Edge functions (Deno `*_test.ts` next to the code, run with `deno test`)

- `normalize()` of RevenueCat responses, using recorded **sanitized** sandbox fixtures: trial, normal, grace, billing issue, cancelled, refunded, expired, family, product change, unknown product.
- Webhook auth: missing, wrong or right header (constant-time helper unit test).
- Push templates: every template exists in the 11 languages (a test iterates the keys).

### 2.4 Flutter (`nour_app/test/`)

- `FamilyCode`: normalize, format and validate, using the same cases as SQL.
- `DeepLinkTarget.parse`: every path in 06 §2.3, plus invalid hosts and schemes.
- `PremiumStatusModel`: expiry with clock skew, offline 72 h rule, `source` priority.
- Paywall: savings % calculation, trial line visibility with and without eligibility (mock datasource).
- `PurchasesErrorCode` → `ApiErrorKey` mapping.

## 3. Manual QA matrix (iOS + Android, real devices)

### 3.1 Subscriptions

| # | Scenario | iOS | Android |
|---|---|---|---|
| S1 | Fresh user → onboarding → paywall shown once → close → never shown again (also after reinstall) | ☐ | ☐ |
| S2 | Start trial (anonymous → forced sign-in → purchase) → server Premium within 10 s → welcome screen | ☐ | ☐ |
| S3 | Trial converts (sandbox accelerated) → still Premium, `period_type = normal` | ☐ | ☐ |
| S4 | Cancel during trial → Premium until the end → free; UI "ends on" | ☐ | ☐ |
| S5 | Monthly renewals ×3 (sandbox) → no gaps | ☐ | ☐ |
| S6 | Billing issue / grace period → still Premium + banner → recovers | ☐ | ☐ |
| S7 | Refund (Apple sandbox refund request / Play console refund) → access removed | ☐ | ☐ |
| S8 | Restore on a reinstall with the same Nour account → Premium | ☐ | ☐ |
| S9 | Restore on a **different** Nour account → "belongs to another account" message | ☐ | ☐ |
| S10 | Solo annual → Family upgrade → group auto-created; iOS proration / Android replacement | ☐ | ☐ |
| S11 | Kill the app during purchase → reopen → status correct (sync) | ☐ | ☐ |
| S12 | Airplane mode after purchase → cached Premium ≤ 72 h → offline paywall error state is clean | ☐ | ☐ |
| S13 | Expiry while on a Premium screen → no crash, the next gated action shows the paywall; Premium reciter → fallback + info sheet | ☐ | ☐ |
| S14 | `premium_enabled = false` → no entry points; paying users keep access | ☐ | ☐ |
| S15 | Mosque account → never sees paywall, banner or gates | ☐ | ☐ |
| S16 | Delete account with an active subscription → warning + manage link; deletion succeeds | ☐ | ☐ |

Sandbox renewal speeds:
- Apple: 1 week ≈ 3 min, 1 month ≈ 5 min, 1 year ≈ 1 h; max 12 renewals.
- Google test: monthly ≈ 5 min, annual ≈ 30 min, trial ≈ 3 min.

Check the current store docs; these values change.

### 3.2 Family (two to five devices, mixed iOS and Android)

| # | Scenario |
|---|---|
| F1 | Owner invites via **share link** → invitee **with** the app installed → link opens Join with the code pre-filled → joins → owner gets a push |
| F2 | Invitee **without** the app → the web page `/f/{code}` → installs → "I have a family code" in onboarding → joins (paywall skipped) |
| F3 | **QR**: scan with the in-app scanner and with the native camera |
| F4 | Typed code with lowercase and a dash (`k7q-2mx`) → works |
| F5 | Fill to 5/5 → the invite button is disabled; a 6th code is refused |
| F6 | Expired code (set `expires_at` in the DB) / revoked code |
| F7 | Member leaves → free immediately; owner removes a member → that member is notified |
| F8 | Owner subscription expires (sandbox) → all members notified and lose Premium; renew → everyone gets it back |
| F9 | Member with own Premium joins → warning shown; `source = own` |
| F10 | Progress page: activity on device B appears on device A after refresh; today's chips are correct across timezones |
| F11 | Leaderboard Week / Month / All match the SQL; ties display correctly; RTL layout |
| F12 | Goal: create a dhikr goal, contribute from 3 devices → 25/50/75/100% pushes, each exactly once |
| F13 | Owner deletes account → members notified, free |
| F14 | Push notification settings toggles respected (family goals off → no milestone push) |

### 3.3 Deep links

All paths in 06 §2.3:
- cold start and warm start;
- from push, local notification, QR and share sheet;
- iOS universal links verified with the `swcutil` / Apple CDN check, Android with `adb shell pm get-app-links com.nourcommunity.nour` (verified state);
- legal pages still open in the browser.

## 4. Store review checklist

**Apple**
- [ ] Subscriptions are created, localized, with a review screenshot, and **submitted together with the app version** (the first IAPs must ship with a version).
- [ ] The paywall shows: price per period, trial terms, auto-renew text, Terms of Use (EULA) + Privacy links, Restore. The close button is visible immediately.
- [ ] The App Store description contains a link to the Terms of Use (or the standard Apple EULA).
- [ ] Review notes: how to reach the paywall, a **demo account** (provided by the client), and the fact that the Family Pack works with invitation codes.
- [ ] App Privacy (nutrition labels) updated: *Purchases → Purchase history*, linked to the user (via RevenueCat).
- [ ] In-App Purchase capability enabled; Family Sharing OFF.

**Google**
- [ ] Subscriptions, base plans and offers are active; the app is uploaded to a track with billing enabled.
- [ ] Data safety form: *Financial info → Purchase history*.
- [ ] The paywall meets the subscription policy (clear price, trial terms, cancellation info).

**Legal (client side, from the quote)**
- [ ] Paid Apps agreement, tax and banking (Apple); payments profile (Google); Apple Small Business Program.
- [ ] Terms of subscription (auto-renewal, trial, cancellation) published on nour-community.com.
- [ ] Privacy policy updated: RevenueCat as processor; family members see each other's name, avatar, streak, ajr and activity.

## 5. Deployment order (production)

1. **Backend, flags off:**
   - set the secrets;
   - push migrations (`supabase db push`), with **P0 first**;
   - deploy functions: `revenuecat-webhook --no-verify-jwt`, `subscription-sync`, `process-push-outbox --no-verify-jwt`;
   - create the Vault secrets; enable pg_cron/pg_net jobs.
2. **RevenueCat:** set the webhook URL and auth; "Send test event" → `revenuecat_events` has a TEST-acknowledged 200 response.
3. Upload the AASA and assetlinks files to the website, and deploy the `/f/{code}` page. Verify them with the Apple and Google validators.
4. Build to **TestFlight / internal testing**. Turn the flags on in production: old app versions have no Premium code, so it's safe while only testers have the new build. Run the QA matrix on production with sandbox purchases.
5. Submit for review.
6. Release: iOS **phased release** (7 days), Android **staged rollout** 10% → 50% → 100% over a week, watching §6.

**Rollback:** turn the flags off (paying users keep access, 03 §8). Never delete subscription data.

## 6. Monitoring (first 30 days, then weekly)

Put these queries in a `docs/v2_premium/ops_queries.sql` file:

```sql
-- Webhook failures (should be 0)
select type, count(*) from public.revenuecat_events where error is not null and received_at > now() - interval '7 days' group by 1;

-- Users the store says active but our snapshot is stale (> 48h without sync while premium)
select user_id from public.subscriptions where premium_expires_at > now() and last_synced_at < now() - interval '48 hours';

-- Push outbox health
select status, count(*) from public.push_outbox where created_at > now() - interval '1 day' group by 1;

-- Family health
select count(*) filter (where public.fn_family_is_active(id)) active, count(*) total from public.family_groups;
```

- Crashlytics: non-fatal tags `premium_activation_timeout`, `revenuecat_error`, `deeplink_unhandled`.
- RevenueCat dashboard: conversions, trial conversions, churn and refunds. This is the business source; don't rebuild it in Firebase.

## 7. Inputs still needed from the client (Kevin)

| Item | Needed for |
|---|---|
| Missing Figma: family progress page | P7 |
| Lottie and illustrations for the paywalls and welcome screen | P4 |
| The list of the 3 free reciters (O4) | P4 |
| Confirmation of O1 (iOS intro offer per group), O2 (week start), O3 (restore behaviour) | P2, P6 |
| Ramadan dates per year (`app_config.ramadan_dates`) | P6 |
| Translation review (11 languages) | P8 |
| Demo account for App Review; legal texts | P8 |
