# Nour V2: Premium, Family Pack and Onboarding — Implementation Guide

> **Audience:** Claude Code (and any developer) implementing the Nour V2 "Premium" scope.
> **Contract:** signed quote `Devis AD202610-11` (08/10/2026, 3,257 € HT). This folder is the technical translation of that quote.
> **Status:** approved spec, implementation not started. Last update: 2026-11-06.

Read this file first, then [01_CONVENTIONS.md](01_CONVENTIONS.md) and [02_SECURITY_RULES.md](02_SECURITY_RULES.md) **before writing any code**. The other files are per-feature specs.

---

## 1. Scope (what the client paid for)

| # | Block | Spec file | Quote price |
|---|---|---|---|
| A | Subscriptions via RevenueCat, server-side status, 7-day free trial, restore, Solo → Family upgrade | [03_SUBSCRIPTIONS_REVENUECAT.md](03_SUBSCRIPTIONS_REVENUECAT.md) | 1,299 € (A+B) |
| B | Paywalls (main, Dua Wall, Reciters, welcome, home banner), animations, single Premium gate, end-of-onboarding paywall | [04_PAYWALL_AND_GATING.md](04_PAYWALL_AND_GATING.md) | (in A) |
| C | Deep links rework, Tools screen fix | [06_DEEPLINKS_TOOLS.md](06_DEEPLINKS_TOOLS.md) | 499 € |
| D | Family Pack: group, invitations, progress page + top 5 by ajr, family goals + push | [05_FAMILY_PACK.md](05_FAMILY_PACK.md) | 1,459 € |
| — | QA, store setup checklist, release | [07_TESTING_AND_RELEASE.md](07_TESTING_AND_RELEASE.md) | — |

### Explicitly OUT of scope

- **Quiz Expert.** It's in `docs/devis_v2_premium_family_onboarding_fr.md` but was removed from the signed PDF. Do not build it.
- AI assistant, Battle Quiz, asynchronous challenges.
- The Dua Wall itself, the Quran player rework and the 10 new reciters: they belong to the **second quote** (`docs/devis_v2_coran_dua_widgets_fr.md`). This scope only provides the **Premium gate + contextual paywalls** they plug into.
- **Native home-screen widgets, including the onboarding widgets step:** moved to a separate project that starts **right after Premium**. Here we only reserve the hooks the widgets will use: `PremiumFeature.premiumWidgets`, `PaywallContext.widget` and the `/widget/{kind}` deep link. Don't build any widget UI, native widget code or onboarding step now.
- Family monthly plan (14.99 €/month): **not now**. Can be added later in the stores and RevenueCat without app changes (see 03 §2).
- Family badges and trophies (excluded by the concept document).

---

## 2. Decisions already validated (do not re-open)

| ID | Decision |
|---|---|
| D1 | **RevenueCat** handles all store purchases. **Supabase is the source of truth for entitlements.** The phone never decides whether a user is Premium. |
| D2 | One SQL function, `public.fn_is_premium(uid)`, computes Premium for the whole backend. The app reads the result through `public.fn_my_premium_status()` and a derived, realtime `user_entitlements` row. |
| D3 | RevenueCat `app_user_id` **= Supabase `auth.uid()`** (the `profiles.id` UUID). Never use RevenueCat anonymous IDs. |
| D4 | Buying and joining a family **require a linked account** (email, Google or Apple), not an anonymous session. |
| D5 | Family invitations: a **6-character code is the invitation**, shareable as a **QR code** or inside a **share message containing a link**. The link only pre-fills the code. No deferred deep-link SDK (Branch, AppsFlyer…). |
| D6 | A valid code lets the user **join immediately** (no owner approval). The owner gets a push and can remove members at any time. |
| D7 | Products: Premium monthly (9.99 €), Premium annual (59.99 €), both with a 7-day free trial; Family annual (89.99 €/year, launch price 69.99 € the first year). **No Family monthly** for now. |
| D8 | Family = owner + up to 4 members (5 people). One group per user. Members' Premium is derived from the owner's subscription. |
| D9 | Family top 5 by cumulative ajr (week / month / all time) is **visible only inside the family**. |
| D10 | **Apple Family Sharing stays OFF** on every product (it can't be turned off once enabled and would bypass our group logic). |
| D11 | Feature flags `premium_enabled` and `family_enabled` in `public.app_config` act as kill switches. |

### Open decisions to confirm with the client (Kevin) — recommendation given

| ID | Question | Recommendation |
|---|---|---|
| O1 | On iOS, Premium and Family in the **same subscription group** (clean upgrade with proration, no double billing) means Apple grants **one introductory offer per group**: a user who already used the Premium free trial will **not** get the Family 69.99 € launch price on iOS. | Same group. Accept the limitation. If needed later, use an Apple *promotional offer* (needs server-signed offers) for upgraders. |
| O2 | Week start for the "week" leaderboard filter. | Monday (ISO week), in the viewer's local timezone (`profiles.tz_offset_minutes`). |
| O3 | Restore behaviour in RevenueCat when the same Apple/Google account is used on two Nour accounts. | "Keep with original App User ID" (prevents sharing one purchase across many Nour accounts). |
| O4 | Which reciters stay free (specs: "3 free reciters, the rest Premium"). The app has 9 today. | Alafasy + 2 chosen by the client, stored in `app_config.free_reciters` so the list can change without a release. |
| O5 | Family "all time" leaderboard: since the member joined the family, or lifetime ajr? | Since joining (fair to new members, ignores pre-P0 anomalies). |

---

## 3. Implementation order (phases)

Each phase ends with something testable and must not break production when merged (feature flags off).

| Phase | Content | Depends on |
|---|---|---|
| **P0** | **Security prerequisites**: close ajr-inflation holes (see 02 §6). Without this the family leaderboard is meaningless. | — |
| **P1** | Backend subscriptions: tables, `fn_is_premium`, `revenuecat-webhook`, `subscription-sync`, `user_entitlements`. | P0 |
| **P2** | Store and RevenueCat configuration (products, entitlements, offering, webhook). Can be done in parallel with P1. | — |
| **P3** | App: RevenueCat SDK, `premiumProvider`, `PremiumGate`, restore, manage subscription. | P1, P2 |
| **P4** | Paywalls + animations + welcome screen + home banner + end-of-onboarding paywall. | P3 |
| **P5** | Deep links rework (single entry point, AASA and assetlinks, `/f/{code}` web page), Tools screen fix. | — (can run in parallel with P3/P4) |
| **P6** | Family backend: tables, join/leave/remove RPCs, invites, leaderboard and overview RPCs, goals, push outbox. | P1 |
| **P7** | Family app: Family hub, invite (code, QR, share), join flow, progress page, top 5, goals. | P3, P5, P6 |
| **P8** | QA matrix, sandbox testing, store review prep, staged rollout. | all |

**One branch per phase** off `develop` (for example `feat/premium-p1-backend`), merged with a PR. Never push directly to `develop` or `main`.

---

## 4. Glossary

| Term | Meaning |
|---|---|
| **Owner** | The person who pays the Family subscription. Has the `family_owner` RevenueCat entitlement. |
| **Member** | One of up to 4 people who joined the owner's group. Pays nothing. |
| **Entitlement** | RevenueCat concept: what a purchase unlocks. We use `premium` and `family_owner`. |
| **Offering / package** | RevenueCat concept: the set of products shown on a paywall. |
| **Grace period** | Store feature: after a billing failure, the user keeps access for a few days while the store retries. Counts as Premium. |
| **Hard gate** | Server-side enforcement (RLS or RPC check). Required for anything stored or computed on our backend. |
| **Soft gate** | Client-only gate, used for content we can't protect server-side (public audio CDNs, home widgets). |
| **Ajr** | Reward points recorded in `public.ajr_log`. |

---

## 5. Definition of Done (applies to every PR)

- [ ] Follows [01_CONVENTIONS.md](01_CONVENTIONS.md) (feature-first folders, Presenter + Riverpod, `SuccessOrError`, `NavigationServices`).
- [ ] Passes every rule in [02_SECURITY_RULES.md](02_SECURITY_RULES.md); the security checklist in 02 §9 is filled in the PR description.
- [ ] New migrations are idempotent, have a header comment, and were tested with `supabase db reset` locally.
- [ ] New strings exist in **all 11 ARB files** (en, fr, ar, de, nl, tr, id, ur, bn, ms, ru). RTL checked for `ar` and `ur`.
- [ ] Each new screen has **loading, empty, error, offline, free and Premium** states.
- [ ] New error keys are added to `ApiErrorKey`, the `ServerFailure.toMessage` switch and the ARBs.
- [ ] Analytics events added to `analytics_events.dart` (see 04 §9 and 05 §11).
- [ ] `flutter analyze` is clean; `make gen-code` was run when routes, freezed classes or assets changed.
- [ ] Manually tested on **one iOS and one Android device** with sandbox purchases where relevant.
- [ ] No secrets in the app or in git. Only the RevenueCat **public** SDK keys go into `.env`.

---

## 6. Files in this folder

| File | Content |
|---|---|
| `00_README.md` | This file: scope, decisions, phases, Definition of Done. |
| `01_CONVENTIONS.md` | Existing architecture and conventions of the app and backend. **Follow them; don't invent new patterns.** |
| `02_SECURITY_RULES.md` | Non-negotiable security rules, P0 prerequisites, PR security checklist. |
| `03_SUBSCRIPTIONS_REVENUECAT.md` | Store + RevenueCat setup, DB schema, webhook, sync, entitlement function, client SDK integration. |
| `04_PAYWALL_AND_GATING.md` | Paywall screens, display rules, Premium gate, banner, expiry behaviour, analytics. |
| `05_FAMILY_PACK.md` | Family data model, invitation codes, join and leave rules, progress page, leaderboard, goals, push notifications. |
| `06_DEEPLINKS_TOOLS.md` | Universal and app links, `/f/{code}` web page, Tools screen fix. |
| `07_TESTING_AND_RELEASE.md` | Test matrix, sandbox procedures, store review checklist, rollout and monitoring. |
