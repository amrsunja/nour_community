# 01 — Existing Architecture & Conventions (follow them)

This describes **how the codebase already works**. New code must look like existing code. Don't introduce new state-management libraries, DI containers, HTTP clients or folder styles.

Repo root: `nour_community/`
- `nour_app/`: Flutter app (iOS + Android), Flutter 3.47.x, Dart `^3.11.5`.
- `backend/supabase/`: migrations, edge functions (Deno), `config.toml`, seeds.
- `docs/`: product and technical docs (this folder: `docs/v2_premium/`).

Branching: `develop` is the integration branch. Work on `feat/...` branches, open PRs to `develop`, release branches are `release/x.y.z`.

---

## 1. Flutter app

### 1.1 Folder layout (feature-first)

```
lib/
  main.dart                      # dotenv.load, Firebase, Crashlytics, Supabase.initialize, Stripe init
  config/                        # app_config.dart, app_flavors.dart (prod only today), app_runner.dart
  gen/                           # flutter_gen (Assets.*)
  src/
    app.dart
    core/
      routing/                   # app_router.dart, route_paths.dart, navigation_services.dart, deep_links_services.dart, guards/
      providers/                 # global providers (navigation, network…)
      network/supabase_client.dart   # `final supabaseClient = Supabase.instance.client;`
      errors/                    # failures/, exceptions/server/ (ServerException, ApiErrorKey)
      locale/arbs/               # app_<lang>.arb (11 languages), gen/
      notifications/             # FCM + local notifications
      utils/                     # typedefs.dart, env_services.dart, talker/, state_management/, share_services.dart
      design_system/             # UI* components, UITheme, tokens
      local/                     # SQLCipher settings DB, secure storage
    features/<feature>/
      data/
        <feature>_repo.dart
        datasources/<feature>_remote_datasource.dart
        models/<thing>_model.dart
      domain/                    # only when needed (onboarding has one)
      ui/
        pages/<thing>_page.dart
        state_management/<thing>_provider.dart + <thing>_state.dart
        widgets/
```

New features for this scope:
- `features/premium/`: RevenueCat service, entitlement repo, premium provider, paywalls, gate widgets.
- `features/family/`: family repo, providers, hub, invite, join, progress, leaderboard, goals.

Spell the datasource folder `datasources` (not the `datasrouces` typo found in `auth` and `notifications`).

### 1.2 State management

- `hooks_riverpod` 2.x, using the **legacy `StateNotifier` API**. Don't use riverpod_generator or `Notifier`/`AsyncNotifier`, to stay consistent.
- A presenter extends `Presenter<State>` or `EventPresenter<State, Event>` (`core/utils/state_management/presenter.dart`) and is exposed by a `StateNotifierProvider` named `xxxProvider`.
- One-shot UI events go through `SingleEventMixin` (`send(event)` / `singleEvents`). Look at `RewardPresenter` (`features/profile/ui/state_management/reward_provider.dart`) for an example.
- Global snackbars: `ref.read(appEventProvider).send(ShowErrorEvent(failure))`, plus `ShowSuccessMessageEvent` and `ShowInfoMessageEvent`.
- Pages are `HookConsumerWidget`s annotated with `@RoutePage()`.
- DI is Riverpod only: `xxxRemoteDataProvider`, then `xxxRepoProvider`, then `xxxProvider` (the presenter). Dependencies are read with `ref.read` in the provider closure.

### 1.3 Data and errors

- `typedef SuccessOrError<T> = Result<T, Failure>` (package `multiple_result`).
- Repos wrap every call in `Failure.exceptionsCatcher(() async => ...)`.
- Datasources throw `ServerException(type: ..., messageKey: ApiErrorKey.xxx)`.
- **Every new error key** needs:
  1. a value in `ApiErrorKey` (`core/errors/exceptions/server/api_error_key.dart`),
  2. a case in the exhaustive `ServerFailure.toMessage` switch,
  3. an `error_api_<key>` string in **all 11 ARB files**.
- Edge functions return `{ "error": "snake_case_key" }` with an HTTP status. The datasource maps known keys to `ApiErrorKey`.
- Presenters handle results with `response.when((data) {...}, (failure) { appEvents.send(ShowErrorEvent(failure)); })`.

### 1.4 Supabase access

- Use the global `supabaseClient` directly in datasources.
- Tables: `.from('t').select()` — **only for tables whose RLS allows it**.
- RPC: `.rpc('fn_xxx', params: {...})` for SECURITY DEFINER functions.
- Edge functions: `.functions.invoke('kebab-name', body: {...})`.
- Realtime: `.stream(primaryKey: ['id'])`, the way `profiles` and `daily_activity` already do it.
- The Dio stack in `core/network/server_api/` is legacy and unused. **Don't use it.**

### 1.5 Navigation

- auto_route 11. To add a route:
  1. add a `RoutePaths` constant,
  2. add an `AutoRoute` in `app_router.dart`,
  3. add a `toXxx()` method on the `NavigationServices` interface and on `NavigationServicesImpl`,
  4. run `make gen-code`.
- Full-screen pages are siblings of `HomeRoute` inside `HomeRouterRoute`.
- Modal or celebration pages use `CustomRoute` with `TransitionsBuilders.fadeIn` (see the reward pages). Paywalls and the welcome-after-purchase screen use the same approach.
- Guards: `AuthGuard` and `MosqueAdminGuard` live in `core/routing/guards/`. **Don't create a route guard for Premium.** Use the in-page `PremiumGate` described in 04 §5, because a guard can't show contextual paywalls cleanly and breaks deep links.

### 1.6 Localization

- ARB files live in `lib/src/core/locale/arbs/`; the template is `app_en.arb`. Access strings with `final l10n = ref.watch(l10nProvider);`.
- Keys are snake_case with a feature prefix: `premium_*`, `paywall_*`, `family_*`.
- Add each key to **all 11 files**. Put the `@key` placeholder metadata in `app_en.arb`.
- **Never hardcode prices.** Use the store's localized `priceString` from RevenueCat.

### 1.7 Env and config

- `.env` is bundled as an asset and gitignored; `.env.dist` is the template. Keys are exposed through `EnvServices` (`core/utils/env_services.dart`).
- New keys: `REVENUECAT_APPLE_API_KEY` (starts with `appl_`) and `REVENUECAT_GOOGLE_API_KEY` (starts with `goog_`). These are **public** SDK keys. Add them to `.env.dist` without values.
- Remote flags: the `public.app_config` table, read by `appConfigProvider` (`features/settings/ui/state_management/app_config_provider.dart`). Add `premium_enabled`, `family_enabled` and `onboarding_paywall_enabled` (see 04 §4).

### 1.8 Logging and analytics

- Use the global `talker` (`talker.info/warning/error/handle(e, st, 'context')`). **Never log** receipts, tokens, emails, invite codes or full RevenueCat `CustomerInfo` JSON.
- Crashlytics is already wired.
- Analytics: add event names to `features/analytics/data/constants/analytics_events.dart` and send them through `analyticsRepoProvider`.

### 1.9 Models and style

- Most models are `Equatable` with a hand-written `fromJson` / `copyWith`. Freezed is used only for a few UI states. **Follow the Equatable style for models.** Freezed is fine for new UI state classes, like the existing `auth_state`.
- Lints: `flutter_lints` + `prefer_single_quotes`.
- Design system: use the existing `UI*` components and `UITheme.of(context)` tokens. Don't hardcode colours.
- Animations: `flutter_animate` and `lottie` are already dependencies. Use them for the paywall animations; don't add new animation packages.

---

## 2. Supabase backend

### 2.1 Migrations

- Location: `backend/supabase/migrations/`. Name: `YYYYMMDDHHMMSS_snake_name.sql`. The latest file today is `20260920000000_mosque_donation_verification.sql`. **New files must sort after it**, for example `20261110000000_premium_p0_ajr_hardening.sql`, `20261110000100_premium_subscriptions.sql`, …
- **Never edit an already-applied migration.** Always add a new one.
- Start each file with a header block:
  ```sql
  -- =============================================================================
  -- <Title>
  -- Why: <reason / spec reference, e.g. docs/v2_premium/03 §4>
  -- =============================================================================
  ```
- Write idempotent DDL:
  - `create table if not exists`
  - `drop policy if exists` then `create policy`
  - `drop trigger if exists` then `create trigger`
  - `create or replace function`
- Enums: `do $$ begin create type ... exception when duplicate_object then null; end $$;`.
- **Adding enum values** (for example to `push_kind`) must be in a **separate migration** from any code that uses the new value.
- `updated_at` columns use the existing trigger `public.set_updated_at()`.
- Optional extensions (`pg_cron`, `pg_net`) must be guarded the way `20260818000100_payments_v2.sql` does it.

### 2.2 RLS and grants

- RLS is enabled on **every** new table, with no exception.
- Policies target `to authenticated` explicitly. `anon` gets nothing.
- Policy names: `<table>_self_read`, `<table>_admin_write`, and so on.
- Money, subscription and log tables: **self-read at most, no client insert/update/delete**. Writes come only from the service role (edge functions) or SECURITY DEFINER functions.
- Cross-user data (family members' progress) is **never** exposed with a broad SELECT policy. Expose it only through SECURITY DEFINER RPCs that check membership and return a whitelist of columns. This is the same pattern as `fn_project_recent_donors`.
- Helpers to reuse:
  - `public.is_admin()`
  - `public.is_trusted_context()`: guard triggers on protected columns
  - `public.fn_local_date(uid)`: the user's local day
  - `public.set_updated_at()`

### 2.3 SQL functions

Template for every SECURITY DEFINER function:

```sql
create or replace function public.fn_example(p_x text)
returns ...
language plpgsql
security definer
set search_path = public          -- always set it; schema-qualify everything anyway
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  ...
end;
$$;
revoke all on function public.fn_example(text) from public, anon;
grant execute on function public.fn_example(text) to authenticated;   -- or service_role only
```

- Names are `fn_*`. Internal-only functions (called by triggers or other functions): `revoke all ... from public, anon, authenticated;`.
- **Never accept a `user_id` parameter from the client** for an action on "the current user". Use `auth.uid()`.
- Raise errors with a stable snake_case message (`raise exception 'family_full'`) so the app can map them to `ApiErrorKey`.

### 2.4 Edge functions (Deno)

- Location: `backend/supabase/functions/<kebab-name>/index.ts`. Shared code lives in `functions/_shared/`: `cors.ts`, `supabase.ts` (`serviceClient()`, `userClient(authHeader)`), `push.ts`, `internal.ts` (`callInternal`).
- JWT functions follow this flow:
  1. handle `OPTIONS`;
  2. `userClient(authHeader).auth.getUser()`, returning 401 if there is no user;
  3. authorise;
  4. write with `serviceClient()`.
- Webhooks and internal functions are set to `verify_jwt = false` in `config.toml`, deployed with `--no-verify-jwt`, and **verify their own secret**.
- Pin dependency versions in imports, the way the existing functions do: `npm:stripe@16.12.0`, `https://esm.sh/@supabase/supabase-js@2`, `https://deno.land/std@0.224.0/...`.
- Atomic business logic belongs **in SQL functions**, not in multi-step edge code. Edge functions call one RPC that does the whole job inside one transaction.
- Secrets come from `Deno.env.get(...)`. Document every new secret in `backend/.env.example`.

### 2.5 Push notifications (existing "Part 1" infrastructure)

- Device tokens: `public.device_tokens`, registered by `fn_register_device_token`.
- Log: `public.notifications_log`.
- Preferences: `profiles.push_prefs` jsonb. A missing key means enabled.
- Sender: the edge function `send-push`. It's internal only (header `x-internal-key = INTERNAL_FUNCTIONS_KEY`) and takes `{kind, title, body, data, userIds, collapseKey}`. Call it with `callInternal('send-push', payload)`.
- `data.link` must be a **deep link** handled by `DeepLinksServices` (see 06).
- New kinds need: `alter type public.push_kind add value if not exists '<kind>'` (in its own migration), **plus** an update to the `PushKind` TS union in `send-push/index.ts`, **plus** a toggle in the app's notification settings if it is user-facing.

### 2.6 Stripe pattern = the model for RevenueCat

`stripe-webhook` is the reference implementation:
- verify the request;
- insert the event id into an events table, and treat a `23505` duplicate as `200 duplicate`;
- process with status guards;
- on failure, delete the event row and return 500 so the provider retries;
- return 200 for unknown event types.

Mirror this in `revenuecat-webhook` (see 03 §5).
