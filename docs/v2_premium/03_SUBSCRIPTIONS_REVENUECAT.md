# 03 — Subscriptions: Stores, RevenueCat, Supabase source of truth

Phases **P1** (backend), **P2** (store and RevenueCat configuration) and **P3** (app integration).
Read [02_SECURITY_RULES.md](02_SECURITY_RULES.md) first.

---

## 1. Architecture

```
            ┌──────────────┐  purchase / restore  ┌───────────────┐
            │  Nour app    │ ───────────────────▶ │ App Store /   │
            │ (purchases_  │ ◀─────────────────── │ Google Play   │
            │  flutter)    │                      └──────┬────────┘
            └──┬───────┬───┘                             │ receipts
   fn_my_premium_status │ invoke subscription-sync       ▼
   + realtime           │                         ┌───────────────┐
   user_entitlements    │                         │  RevenueCat   │
               │        │                         └──┬─────────▲──┘
               ▼        ▼                  webhook   │         │ GET /v1/subscribers/{uid}
         ┌─────────────────────────┐   (any event)   │         │ (secret key)
         │ Supabase                │ ◀───────────────┘         │
         │  edge: revenuecat-webhook ─────────────────────────┘
         │  edge: subscription-sync ──────────────────────────┘
         │  SQL : fn_rc_apply_snapshot → subscriptions
         │        fn_is_premium (single truth) → user_entitlements (realtime cache)
         └─────────────────────────┘
```

Principles:
1. **RevenueCat validates receipts. Supabase decides access.**
2. **Webhook = trigger, REST = state.** We never build state from event payloads. We fetch the customer from RevenueCat and store a snapshot, so ordering, retries and duplicates stop mattering.
3. **One function decides Premium:** `public.fn_is_premium(uid)`. Everything else (the realtime cache, the RPC for the app, RLS helpers) derives from it.

---

## 2. Store products (P2)

### 2.1 Identifiers (use exactly these)

| Plan | App Store product ID | Google Play subscription : base plan | Price | Offer |
|---|---|---|---|---|
| Premium monthly | `nour_premium_monthly` | `nour_premium` : `monthly` | 9.99 € / month | 7-day free trial |
| Premium annual | `nour_premium_annual` | `nour_premium` : `annual` | 59.99 € / year | 7-day free trial |
| Family annual | `nour_family_annual` | `nour_family` : `annual` | 89.99 € / year | Launch: 69.99 € for the first year |
| *(later)* Family monthly | `nour_family_monthly` | `nour_family` : `monthly` | 14.99 € / month | — |

On Android, RevenueCat reports Play products as `subscriptionId:basePlanId` (for example `nour_premium:annual`).

### 2.2 App Store Connect

- **Prerequisites (client side):** Paid Apps agreement signed, tax and banking filled in, Small Business Program enrolled (15% commission).
- **One subscription group: "Nour Premium".** Levels, highest first:
  1. `nour_family_annual`
  2. `nour_premium_annual`
  3. `nour_premium_monthly`

  With one group, moving from Premium to Family is an **upgrade**: it is immediate and Apple refunds the unused part. A user can never hold both. ⚠️ **The introductory offer is "one per group"**: a user who already had the Premium trial won't get the Family launch price on iOS (decision O1).
- Introductory offers:
  - `nour_premium_monthly` and `nour_premium_annual`: **Free, 1 week**.
  - `nour_family_annual`: **Pay up front, 69.99 €, duration 1 year**.
- **Family Sharing: OFF** on every product.
- Localized display names and descriptions in the 11 app languages, or at least en, fr and ar.
- Review screenshot of the paywall, and review notes explaining how to reach it.
- App Store Server Notifications V2 URL: set the **RevenueCat** URL given in the RevenueCat dashboard.
- Upload the In-App Purchase key (`.p8`) to RevenueCat; it is needed for StoreKit 2 and offers.

### 2.3 Google Play Console

- Subscription `nour_premium`:
  - base plans `monthly` (P1M, 9.99 €) and `annual` (P1Y, 59.99 €), both auto-renewing;
  - offer `trial-7d` on each base plan: free trial of 7 days, eligibility "**New customer acquisition — Never had this subscription**".
- Subscription `nour_family`:
  - base plan `annual` (P1Y, 89.99 €);
  - offer `launch-year1`: single payment phase of 69.99 € for 1 year, eligibility "Never had this subscription".
- Grace period: enabled (default 7 days for annual, 3 for monthly). Account hold: enabled.
- Real-time developer notifications: Pub/Sub topic set up following RevenueCat's guide.
- Service account credentials uploaded to RevenueCat.
- License testers added for sandbox testing.

### 2.4 RevenueCat project

- **Apps:** iOS `com.nourcommunity.nour` and Android `com.nourcommunity.nour`.
- **Entitlements:**
  - `premium`: attached to **all** products (Premium monthly, Premium annual, Family annual).
  - `family_owner`: attached to **Family products only**.
- **Offering `default`:**
  - `$rc_monthly` → `nour_premium_monthly` / `nour_premium:monthly`
  - `$rc_annual` → `nour_premium_annual` / `nour_premium:annual`
  - custom package `family_annual` → `nour_family_annual` / `nour_family:annual`
- Offering metadata, read by the paywall: `{ "highlight": "$rc_annual", "show_family": true }`. This allows changing the highlighted offer without an app release. An optional `copy` key drives the paywall wording (titles, benefits, plan names, badges, CTA) with ARB fallback. Prices always come from the stores. Schema: 09 §C6.1.
- **Restore behavior:** "Keep with original App User ID" (decision O3).
- **Webhook:**
  - URL: `https://<project-ref>.supabase.co/functions/v1/revenuecat-webhook`
  - Authorization header value: a long random secret (≥ 32 bytes), stored as Supabase secret `REVENUECAT_WEBHOOK_AUTH`
  - Environment: send **both** sandbox and production events.
- **API keys:**
  - public `appl_...` and `goog_...` go in the app `.env`;
  - **secret** key go only in the Supabase secret `REVENUECAT_SECRET_API_KEY`. Use a key that works with the REST endpoint you implement (§5.3).

---

## 3. Data model (P1 migration `..._premium_subscriptions.sql`)

> Family tables are created in P6 (see [05_FAMILY_PACK.md](05_FAMILY_PACK.md)). In P1, `fn_is_premium` only checks the user's own subscription; P6 replaces it with `create or replace` to add the family branch.

### 3.1 `revenuecat_events` — webhook idempotency and audit (service role only)

```sql
create table if not exists public.revenuecat_events (
  id            text primary key,              -- RevenueCat event.id
  type          text not null,                 -- INITIAL_PURCHASE, RENEWAL, CANCELLATION, ...
  app_user_id   text,                          -- no FK on purpose (audit survives account deletion)
  environment   text,                          -- SANDBOX | PRODUCTION
  event_at      timestamptz,                   -- from event.event_timestamp_ms
  payload       jsonb not null,                -- event object minus subscriber_attributes (PII)
  received_at   timestamptz not null default now(),
  processed_at  timestamptz,
  error         text
);
create index if not exists revenuecat_events_user_idx on public.revenuecat_events(app_user_id, received_at desc);
alter table public.revenuecat_events enable row level security;   -- no policies => service_role only
revoke all on table public.revenuecat_events from anon, authenticated;
```

Retention: a pg_cron job deletes rows older than 400 days (guarded pg_cron block, like `payments-expire-pending`).

### 3.2 `subscription_products` — product catalog (readable, admin-writable)

```sql
create table if not exists public.subscription_products (
  store_product_id text primary key,  -- exactly as RevenueCat reports it
  plan             text not null check (plan in ('premium_monthly','premium_annual','family_annual','family_monthly')),
  is_family        boolean not null default false,
  created_at       timestamptz not null default now()
);
insert into public.subscription_products(store_product_id, plan, is_family) values
  ('nour_premium_monthly','premium_monthly',false), ('nour_premium:monthly','premium_monthly',false),
  ('nour_premium_annual','premium_annual',false),   ('nour_premium:annual','premium_annual',false),
  ('nour_family_annual','family_annual',true),      ('nour_family:annual','family_annual',true),
  ('nour_family','family_annual',true),             ('nour_premium','premium_annual',false)  -- fallbacks if REST returns subscription id only
on conflict (store_product_id) do nothing;
```

Policies: `select to authenticated using (true)`, and `for all using (is_admin()) with check (is_admin())`.
The catalog is used only for **display and analytics** (`plan`). Access is decided by RevenueCat **entitlements**, never by product ids.

### 3.3 `subscriptions` — one snapshot row per user (self-read only)

```sql
create table if not exists public.subscriptions (
  user_id                    uuid primary key references public.profiles(id) on delete cascade,
  premium_expires_at         timestamptz,   -- end of access for entitlement 'premium' (incl. grace). 'infinity' if non-expiring
  family_owner_expires_at    timestamptz,   -- same for entitlement 'family_owner'
  product_id                 text,          -- product backing 'premium'
  plan                       text,          -- from subscription_products, null if unknown
  store                      text,          -- app_store | play_store | ...
  environment                text not null default 'production' check (environment in ('production','sandbox')),
  period_type                text,          -- trial | intro | normal | promotional
  will_renew                 boolean,
  billing_issue_detected_at  timestamptz,
  grace_period_expires_at    timestamptz,
  unsubscribe_detected_at    timestamptz,
  refunded_at                timestamptz,
  original_purchase_at       timestamptz,
  management_url             text,
  last_event_id              text,
  last_event_type            text,
  last_synced_at             timestamptz not null default now(),
  created_at                 timestamptz not null default now(),
  updated_at                 timestamptz not null default now()
);
-- trigger set_updated_at; RLS: subscriptions_self_read (user_id = auth.uid() or is_admin()); no write policies.
```

### 3.4 `user_entitlements` — derived realtime cache for the app (self-read only)

```sql
create table if not exists public.user_entitlements (
  user_id          uuid primary key references public.profiles(id) on delete cascade,
  is_premium       boolean not null default false,
  source           text not null default 'none' check (source in ('none','own','family')),
  expires_at       timestamptz,          -- when the current access ends (null when not premium)
  plan             text,
  is_family_owner  boolean not null default false,
  family_group_id  uuid,                 -- filled from P6
  will_renew       boolean,
  in_grace_period  boolean not null default false,
  billing_issue    boolean not null default false,
  is_trial         boolean not null default false,
  updated_at       timestamptz not null default now()
);
-- RLS self-read; add to supabase_realtime publication (guarded do-block like donation_subscriptions).
```

**Never** read `user_entitlements` for server-side decisions; use `fn_is_premium`. This table only gives the app a reactive signal. The app also checks `expires_at` against the current time, because the row may still say `true` for a few minutes after expiry until the EXPIRATION webhook arrives.

### 3.5 Functions

| Function | Grants | Purpose |
|---|---|---|
| `fn_is_premium(p_user uuid) returns boolean` | **service_role only** (+ owner); revoked from public, anon and authenticated | THE single truth. Callable from other SECURITY DEFINER functions. |
| `fn_current_user_is_premium() returns boolean` | authenticated | `= fn_is_premium(auth.uid())`. Use it **in RLS policies and RPC checks** of Premium features (Dua Wall posting in the second quote, etc.). It never leaks other users' status. |
| `fn_my_premium_status() returns table(...)` | authenticated | Live computation for the app: `is_premium, source, expires_at, plan, is_family_owner, family_group_id, will_renew, in_grace_period, billing_issue, is_trial, management_url, server_now`. |
| `fn_rc_apply_snapshot(p_user uuid, p_snap jsonb, p_event_id text, p_event_type text) returns void` | **service_role only** | Upserts `subscriptions` and detects transitions (§3.6). Calls `fn_refresh_entitlements` for the user (and, from P6, for all members of the user's group), and creates the family group when `family_owner` becomes active (P6). |
| `fn_refresh_entitlements(p_users uuid[]) returns void` | internal (revoked from all except service_role) | Recomputes `user_entitlements` rows from `fn_is_premium` + `subscriptions` (+ family tables from P6). |
| `fn_refresh_expired_entitlements() returns int` | internal; pg_cron `*/15 * * * *` | Cosmetic: flips cached rows where `is_premium and expires_at < now()`. Never extends access. |
| `fn_admin_subscription_lookup(p_user uuid)` | authenticated + `is_admin()` check | Support tool: snapshot + last 20 events (without payload). |

P1 version of `fn_is_premium`:

```sql
create or replace function public.fn_is_premium(p_user uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.subscriptions s
    where s.user_id = p_user and s.premium_expires_at > now()
  );
$$;
revoke all on function public.fn_is_premium(uuid) from public, anon, authenticated;
grant execute on function public.fn_is_premium(uuid) to service_role;
```

The P6 version adds `or exists (member of a group whose owner has family_owner_expires_at > now())`. See 05 §4.

### 3.6 Transitions detected in `fn_rc_apply_snapshot`

Compare the old row and the new snapshot **inside the same transaction**, then write an outbox row (05 §10) and/or an analytics row:

| Transition | Action |
|---|---|
| `family_owner`: inactive → active | P6: create `family_groups` for the owner if none exists (`fn_family_ensure_group`). |
| `family_owner`: active → inactive | P6: push `family_premium_ended` to members, refresh their entitlements. |
| `billing_issue_detected_at`: null → set, for a family owner | P6: push `family_billing_issue` to the **owner only**. |
| `refunded_at`: null → set | Log; access ends through the expiry date. |

---

## 4. Snapshot normalization (TypeScript, `_shared/revenuecat.ts`)

The edge code converts the RevenueCat REST response into the `p_snap` jsonb. **Before you write the mapper, log one real sandbox response** (without PII) and adjust the field names. Don't guess. Expected v1 shape:

```jsonc
// GET https://api.revenuecat.com/v1/subscribers/{app_user_id}
{
  "subscriber": {
    "management_url": "https://apps.apple.com/account/subscriptions",
    "entitlements": {
      "premium":      { "expires_date": "2026-12-01T10:00:00Z", "grace_period_expires_date": null, "product_identifier": "nour_premium_annual", "purchase_date": "..." },
      "family_owner": { ... }                     // only for family products
    },
    "subscriptions": {
      "nour_premium_annual": {
        "expires_date": "...", "period_type": "trial", "store": "app_store", "is_sandbox": true,
        "unsubscribe_detected_at": null, "billing_issues_detected_at": null,
        "grace_period_expires_date": null, "refunded_at": null,
        "original_purchase_date": "...", "ownership_type": "PURCHASED"
      }
    }
  }
}
```

Mapping rules:
- `premium_expires_at` = `max(entitlements.premium.expires_date, entitlements.premium.grace_period_expires_date)`.
  - A `null` `expires_date` on an existing entitlement means non-expiring: store `'infinity'`.
  - No `premium` entitlement: `null`.
- `family_owner_expires_at`: same rule on `entitlements.family_owner`.
- Details (`period_type`, `store`, `is_sandbox → environment`, `unsubscribe_detected_at`, `billing_issues_detected_at`, `grace_period_expires_date`, `refunded_at`, `original_purchase_date`) come from `subscriptions[entitlements.premium.product_identifier]`.
- `will_renew` = `unsubscribe_detected_at == null && refunded_at == null`.
- Ignore any subscription whose `ownership_type == "FAMILY_SHARED"`. It shouldn't exist, because Family Sharing is off; log a warning if it does.
- Map `plan` through `subscription_products`. An unknown product → `plan = null` plus a warning log, but **access still follows the entitlement**.

---

## 5. Edge function `revenuecat-webhook` (P1)

`config.toml`: `[functions.revenuecat-webhook] verify_jwt = false`. Deploy with `--no-verify-jwt`.

### 5.1 Algorithm

```
1.  if method != POST                         → 405
2.  auth = req.headers.get('authorization')
    if !timingSafeEqual(auth, 'Bearer ' + REVENUECAT_WEBHOOK_AUTH) and
       !timingSafeEqual(auth, REVENUECAT_WEBHOOK_AUTH)            → 401   (accept both forms; configure one)
3.  body = await req.json(); ev = body.event
    if !ev?.id || !ev?.type                    → 400
4.  if ev.type == 'TEST'                       → 200 {ok:true}
5.  insert revenuecat_events(id, type, app_user_id, environment, event_at, payload = ev without subscriber_attributes)
    on 23505                                   → 200 {duplicate:true}
6.  users = unique([ev.app_user_id, ev.original_app_user_id, ...(ev.aliases ?? []),
                    ...(ev.transferred_from ?? []), ...(ev.transferred_to ?? [])])
            .filter(isUuid)
    users = users ∩ (select id from profiles where id = any(users))
    if users empty → mark processed with error='no_known_user'; 200
7.  for uid in users (sequential, max 6):
       snap = await fetchSubscriber(uid)       // REST, 10 s timeout, 2 retries with backoff on 429/5xx
       await service.rpc('fn_rc_apply_snapshot', {p_user: uid, p_snap: normalize(snap), p_event_id: ev.id, p_event_type: ev.type})
8.  update revenuecat_events set processed_at = now() where id = ev.id
9.  → 200
on any exception after step 5:
    delete from revenuecat_events where id = ev.id   // let RevenueCat retry (same as stripe-webhook)
    → 500
```

### 5.2 Events that matter

You don't need a `switch` on the type, because every event triggers a re-sync. These events must all be tested (07 §3):
`INITIAL_PURCHASE`, `RENEWAL`, `CANCELLATION` (also refunds: `cancel_reason = CUSTOMER_SUPPORT`), `UNCANCELLATION`, `EXPIRATION`, `BILLING_ISSUE`, `PRODUCT_CHANGE` (Solo ↔ Family), `TRANSFER`, `SUBSCRIPTION_EXTENDED`, `SUBSCRIPTION_PAUSED` (Android), `TEMPORARY_ENTITLEMENT_GRANT`, `REFUND_REVERSED`.

### 5.3 REST client (`_shared/revenuecat.ts`)

```ts
const RC_BASE = 'https://api.revenuecat.com/v1';
export async function fetchSubscriber(appUserId: string) {
  const res = await fetch(`${RC_BASE}/subscribers/${encodeURIComponent(appUserId)}`, {
    headers: { Authorization: `Bearer ${Deno.env.get('REVENUECAT_SECRET_API_KEY')}`, 'Content-Type': 'application/json' },
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) throw new Error(`rc_${res.status}`);
  return await res.json();
}
```

Check the current RevenueCat REST documentation when you implement this. If the project only has API v2 keys, use the v2 customer endpoints instead and adapt `normalize()`. Keep the **output** of `normalize()` identical so the SQL doesn't change.

---

## 6. Edge function `subscription-sync` (P1)

JWT-protected (`verify_jwt = true`). The app calls it after a purchase or restore, and on app start when `user_entitlements.updated_at` is older than 24 h.

```
1. user = userClient(auth).auth.getUser()            → 401 if none
2. if user.is_anonymous                               → 403 {error:'account_required'}
3. row = select last_synced_at from subscriptions where user_id = user.id
   if row and now - last_synced_at < 30 s             → return fn_my_premium_status (no RevenueCat call)
4. snap = fetchSubscriber(user.id)
5. rpc fn_rc_apply_snapshot(user.id, normalize(snap), null, 'SYNC')
6. return 200 { status: <fn_my_premium_status row> }
errors → 502 {error:'store_sync_failed'}
```

---

## 7. App integration (P3)

### 7.1 Dependencies

- Add `purchases_flutter`, **pinned** to the latest stable version at implementation time (check its iOS 15 and Android minSdk compatibility).
- **Remove** the unused `in_app_purchase` and `in_app_purchase_storekit`. They are never imported, and a second StoreKit observer can interfere.
- Don't add `purchases_ui_flutter`: our paywalls are custom-built (04).
- Android: `MainActivity` already extends `AudioServiceFragmentActivity` (a `FlutterFragmentActivity`) with `launchMode="singleTop"`, which works with the SDK. Don't change it.
- iOS: enable the **In-App Purchase** capability in `Runner.entitlements` / Xcode.

### 7.2 Files to create

```
features/premium/
  data/
    datasources/revenuecat_datasource.dart       # only place that imports purchases_flutter
    datasources/premium_remote_datasource.dart   # rpc fn_my_premium_status, invoke subscription-sync, stream user_entitlements
    models/premium_status_model.dart             # Equatable, fromJson of fn_my_premium_status / user_entitlements
    models/paywall_package_model.dart            # app-level view of a RevenueCat Package (id, kind, priceString, period, intro offer)
    premium_repo.dart
  ui/
    state_management/premium_provider.dart       # PremiumPresenter (global), premium_state.dart
    state_management/paywall_provider.dart       # PaywallPresenter (per paywall), paywall_state.dart
    pages/paywall_page.dart, premium_welcome_page.dart, manage_subscription_page.dart
    widgets/premium_gate.dart, premium_badge.dart, premium_home_banner.dart, ...
```

`RevenueCatDatasource` wraps `Purchases` so nothing else in the app touches it. It exposes `configure(uid)`, `logIn(uid)`, `logOut()`, `getOfferings()`, `purchase(package, {upgradeFrom})`, `restore()`, `customerInfoStream`, `managementUrl`. Map `PurchasesErrorCode` to `ServerException`:

| PurchasesErrorCode | ApiErrorKey | UX |
|---|---|---|
| `purchaseCancelledError` | — (not an error) | Silent. |
| `paymentPendingError` | `purchasePending` | "Payment pending approval" (Ask to Buy, slow card). Keep listening. |
| `productAlreadyPurchasedError` | `alreadySubscribed` | Trigger `restore()` + sync. |
| `receiptAlreadyInUseError` / `receiptInUseByOtherSubscriberError` | `purchaseOwnedByOtherAccount` | "This purchase belongs to another Nour account." |
| `storeProblemError`, `networkError` | `storeUnavailable` | Retry button. |
| `purchaseNotAllowedError` | `purchasesNotAllowed` | "Purchases are disabled on this device." |
| `ineligibleError` | — | Hide trial text, continue. |
| other | `purchaseFailed` | Generic. |

### 7.3 Lifecycle (where to hook)

| Moment | Code location | Action |
|---|---|---|
| App start | `main.dart` | `Purchases.setLogLevel(kDebugMode ? debug : warn)`. **Don't configure yet.** |
| User identified | `AuthPresenter._identify()` (where analytics already gets the user id) | First time: `configure(PurchasesConfiguration(key)..appUserID = uid)`. After that: `logIn(uid)` when the uid changed. Then `premiumProvider.start()`. |
| Session ends | `AuthPresenter._endSession` | `premiumProvider.reset()`, then `logOut()` (catch the error). |
| Anonymous → linked (email, Apple or Google link) | after `updateUser` / `linkIdentity` | The uid is unchanged, so no `logIn` is needed. Call `subscription-sync` if a purchase happened while anonymous (shouldn't happen, see R4.3). |
| Email OTP switch to an **existing** account | `verifyEmailOtp` path | The uid changes, so `logIn(newUid)` and restart the premium provider. |
| App resume | existing lifecycle observer | `premiumProvider.refresh()` (RPC; also sync if older than 24 h). |

### 7.4 `PremiumPresenter` (global)

State:

```dart
class PremiumState extends Equatable {
  final PremiumStatusModel status;       // isPremium, source, expiresAt, plan, isFamilyOwner, familyGroupId, willRenew, inGrace, billingIssue, isTrial, managementUrl
  final bool isLoading;
  final bool isActivating;               // purchase done, waiting for server
  final DateTime? serverNowAtFetch;      // to compute clock skew
}
```

Behaviour:
- `start()`: call the RPC `fn_my_premium_status`, subscribe to the `user_entitlements` realtime stream for `auth.uid()`, and listen to the RevenueCat `customerInfoStream`. Any **change** from the store triggers `subscription-sync`; the store info itself is never used as truth.
- Derived provider: `isPremiumProvider = Provider<bool>`. It is true when `status.isPremium && (status.expiresAt == null || status.expiresAt.isAfter(nowCorrectedForSkew))`. It **doesn't** depend on the `premium_enabled` flag, so paying users keep access when the flag is off.
- Derived provider: `canSellPremiumProvider = Provider<bool>` = `appConfig.premium_enabled`. It controls only the purchase entry points: paywalls, banner and "See plans" buttons.
- Expiry timer: when `expiresAt` is within the next 24 h, schedule a `Timer` at `expiresAt` that calls `refresh()`.
- Offline: keep the last known status in memory, and persist it in the SQLCipher `settings` table as JSON `{isPremium, source, expiresAt, fetchedAt}`. Trust it offline for at most **72 h** after `fetchedAt`, and never beyond `expiresAt`.

### 7.5 Purchase flow (`PaywallPresenter.purchase(package)`)

```
1. if authSession.isAnonymous → nav.toSignIn(reason: paywall) ; on success resume step 2 ; on cancel abort
2. state = purchasing ; analytics paywall_purchase_started
3. result = revenueCat.purchase(package, upgradeFrom: currentSoloProductIdIfAndroidUpgrade)
4. cancelled → state idle (analytics paywall_purchase_cancelled) ; error → ShowErrorEvent
5. success → premiumPresenter.activating() → invoke subscription-sync
6. if status.isPremium → nav.toPremiumWelcome(plan) (replace paywall)
   else poll sync at +2 s, +5 s, +10 s while also listening to realtime
7. after 15 s still not premium → show "Purchase received — activation in progress. We'll notify you." keep listening; log warning to talker + Crashlytics non-fatal
```

**Restore** (`Restore purchases` link on every paywall, and in Settings → Subscription): `restore()` → `subscription-sync` → if premium, show the welcome screen; otherwise "No active subscription found for this Apple/Google account". Handle `receiptAlreadyInUse` with the "another Nour account" message.

### 7.6 Solo → Family upgrade

- **iOS:** buy the `family_annual` package normally. StoreKit applies the upgrade within the group: it is immediate and the unused Solo time is refunded pro rata.
- **Android:** pass `GoogleProductChangeInfo(oldProductIdentifier: <active solo product id, e.g. 'nour_premium:annual'>, prorationMode: GoogleProrationMode.immediateWithTimeProration)`. The old product id comes from `CustomerInfo.activeSubscriptions` (store data is fine here; it only selects the old product).
- The server receives `PRODUCT_CHANGE` / `INITIAL_PURCHASE`. `family_owner` becomes active and the group is auto-created (P6).
- **Family → Solo downgrade** isn't offered in-app. It happens through store management (deferred to renewal by both stores). When `family_owner` expires, see 05 §4.

### 7.7 Settings → "Subscription" screen (`manage_subscription_page.dart`)

It shows:
- the plan, the renewal or expiry date, the trial end and "Billing problem — update your payment method" when `billing_issue`;
- the source ("Included in Karim's Family Pack" for members);
- buttons: **Manage subscription** (`managementUrl` via `url_launcher`), **Restore purchases**, and **See plans** (paywall) when the user is free.

---

## 8. Edge cases (all must be handled and tested)

| Case | Expected behaviour |
|---|---|
| Webhook arrives before or after the client sync | The order doesn't matter: both write a fresh REST snapshot. |
| Webhook delayed or lost | The client sync after the purchase covers it; the 24 h staleness sync covers renewals. |
| Duplicate webhook | Second insert gets `23505` → 200, no-op. |
| Billing issue with a grace period | Still Premium until `grace_period_expires_at`; banner "Update payment method"; owner push for Family. |
| Cancellation (auto-renew off) | Premium until `expires_at`; UI shows "Ends on <date>" and offers to resubscribe. |
| Refund | Access removed at the next snapshot (RevenueCat sets the expiry to the refund time). |
| Expiry | `fn_is_premium` turns false at `expires_at` exactly; the cache is fixed by the EXPIRATION webhook and the 15-min cron; the app timer locks the UI. |
| Trial converts | `RENEWAL` → `period_type = normal`; nothing to do. |
| Trial cancelled | Premium until the end of the trial, then free. |
| Restore on another Nour account | Fails (`Keep with original App User ID`), with a clear message. |
| Same device, user B signs in after user A | `logIn(B)`; B's status is fetched; A's cached status is cleared in `reset()`. |
| Reinstall | Supabase sign-in → same uid → status from the server; no restore needed. |
| Member of a family also has their own Premium | `source = 'own'` takes priority in the display; the Family hub shows "You can cancel your own subscription" + the manage link. |
| Sandbox purchase in a production build (App Review) | Grants Premium; `environment = sandbox`. |
| Store price change | Nothing on our side; the stores notify users. |
| `premium_enabled = false` (kill switch) | Purchase entry points are hidden (`canSellPremiumProvider` is false). Paying users **keep** access (`isPremiumProvider` ignores the flag). Gated features show a neutral "Coming soon" state for free users instead of a paywall. |
