# Nour — instructions for Claude Code

Nour is an Islamic app: a Flutter app in `nour_app/` and a Supabase backend in `backend/supabase/`. Product and technical docs are in `docs/`.

## Current project: V2 Premium (RevenueCat), Family Pack, onboarding

Before touching anything related to Premium, subscriptions, paywalls, Family, deep links, onboarding or the Tools screen, **read `docs/v2_premium/00_README.md`**, then:
- `docs/v2_premium/01_CONVENTIONS.md`: how this codebase is built. Follow it, don't invent new patterns.
- `docs/v2_premium/02_SECURITY_RULES.md`: non-negotiable rules + the PR security checklist.
- The feature spec for the phase you're on (03–07).

## Rules that always apply

- The phone never decides access. Premium = `public.fn_is_premium(uid)` on the server. RevenueCat validates receipts; Supabase decides.
- Every new table has RLS. Subscription, family and money tables have no client write policies.
- Every SECURITY DEFINER function: `set search_path`, `auth.uid()` check, `revoke ... from public, anon`, explicit grant.
- Never take a `user_id`, ajr amount, price or product from the client as truth.
- Never edit an applied migration; add a new idempotent one (`YYYYMMDDHHMMSS_name.sql`, sorted after the latest).
- Secrets only in Supabase function secrets / Vault. The app only holds public keys (`appl_`, `goog_`, Supabase anon, Stripe `pk_`).
- New strings go in all 11 ARB files (`nour_app/lib/src/core/locale/arbs/`). Check RTL for ar and ur.
- New error keys: `ApiErrorKey` + `ServerFailure.toMessage` switch + `error_api_*` ARB strings.
- Navigation goes through `NavigationServices`. Links go through `DeepLinksServices.open()`.
- Run `make gen-code` after route, freezed or asset changes, and `flutter analyze` before committing.
- Work on `feat/...` branches off `develop`. Never push to `develop` or `main` directly.
