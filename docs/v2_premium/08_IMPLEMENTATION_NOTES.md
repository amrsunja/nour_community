# 08 — Implementation notes (premium-features branch)

What was built against specs 00–07, where it deviates, and what still needs a human.
Last update: 2026-11-06.

## 1. What is implemented

| Phase | Where |
|---|---|
| P0 ajr hardening | `migrations/20261110000000_premium_p0_ajr_hardening.sql` |
| Push kinds + outbox | `…000100_premium_push_kinds.sql`, `…000200_push_outbox.sql`, `functions/process-push-outbox`, `_shared/push_templates.ts`, `send-push` (new kinds, preference mapping, always-on transactional kinds) |
| P1 subscriptions | `…000300_premium_subscriptions.sql` (`fn_is_premium`, `fn_entitlement_snapshot`, `fn_rc_apply_snapshot`, `user_entitlements` realtime cache, crons), `functions/revenuecat-webhook`, `functions/subscription-sync`, `_shared/revenuecat.ts` |
| Onboarding paywall flag | `…000400_premium_onboarding_paywall.sql` (server-only column + guard triggers) |
| P6 Family backend | `…000500_family_pack.sql`, `…000600_family_goals.sql` |
| P3 app | `features/premium/data/*`, `purchases_flutter` pinned to 10.19.0 (11.0.1 needs `PurchasesHybridCommon 20.3.0`, not published on CocoaPods yet) (RevenueCat datasource is the only `purchases_flutter` import), `premium_provider.dart` (global status, realtime, 72 h offline cache, expiry timer, trial reminder) |
| P4 paywalls | `paywall_page.dart` (all contexts), teaser sheets (Dua Wall / Reciters), `premium_welcome_page.dart`, `manage_subscription_page.dart`, `premium_home_banner.dart`, single `PremiumGate` + `PremiumFeature` registry, end-of-onboarding paywall (`onboarding_paywall_provider.dart`) |
| P5 deep links + Tools | `deep_link_target.dart`, `deep_link_listener.dart`, `deep_links_services.dart`, local notification taps, Info.plist / AndroidManifest, `docs/v2_premium/web/*` (AASA, assetlinks, `/f/{code}` page) |
| P7 Family app | `features/family/*`: hub (all 05 §2 states), invite sheet (code, countdown, QR, share, copy, new code, revoke), join flow (typed / link / QR / onboarding, preview, warnings), scanner, member progress, top 5, goals |
| Tests | `backend/supabase/tests/*.test.sql` (pgTAP, 348 assertions, passing on a local Postgres 17 with a pgTAP shim), `tests/concurrency/family_join_race.ts` (not run: no Deno locally), `_shared/*_test.ts` (Deno, not run), `nour_app/test/**` (Flutter, passing) |

## 2. Deviations / additions (please review)

1. **Rate limit (05 §5.3/5.4) is stricter**: `invite_expired`, `family_inactive` and `family_full` answers of preview (and expired in join) also record a failed attempt, so preview can't be used as a free oracle.
2. **`fn_family_create_invite(p_force_new boolean default false)`** reuses the latest valid pending invite server-side (05 §6.3 "don't burn invites").
3. **Owner who dissolved while Family is still active** can restart a group: `fn_family_create_invite` recreates it when the caller has an active `family_owner` entitlement and is in no family. The hub shows "Set up your family" for that case.
4. **Transition detection fix** (found by the DB tests): "family was active" is evaluated against the previous snapshot's `last_synced_at`, because the EXPIRATION webhook always arrives after the expiry instant.
5. **`fn_family_preview_invite` returns `my_status`** (`none` / `member_of_this` / `owner_of_this` / `in_other_family`) to drive the blocked / already-member states without a second call.
6. **Paywall benefits**: Figma lists "AI Progress Assistant" and "Expert Quiz". Both are out of scope (00 §1), so they are **not** advertised (App Review 2.3.1 / 3.1.1 risk). Benefits shown: Dua Wall, premium reciters, premium widgets, Family Pack. ⚠️ Dua Wall and widgets ship in later projects: confirm with the client that advertising them now is acceptable, or remove those two rows until they ship (`premium_widgets.dart → PremiumBenefit`).
7. **Close button** is top-end, as in Figma (04 §2.1 says top-start). It is visible immediately and 44×44.
8. **No strike-through "€84.99/year"** as in Figma: it would be a price we compute ourselves. The paywall shows the store `pricePerMonthString` instead ("Just €4.99/month, billed yearly") and the savings badge computed from store prices.
9. **Contextual paywalls** (Dua Wall / Reciters) follow Figma: a teaser bottom sheet first, then the full paywall with prices (the store sheet never opens from a screen without prices).
10. **Home banner** sits under the streak week row (Figma), not under the Daily Ajr card (04 §6).
11. **Family goal creation** is a bottom sheet, not a separate page.
12. **Trial reminder** never triggers a notification-permission prompt; it is scheduled only when notifications are already allowed. The text doesn't include the price (the server status doesn't carry it).
13. **iOS local-notification taps**: `AppDelegate.swift` now sets `UNUserNotificationCenter.current().delegate = self` (needed for local reminder taps). Verify FCM foreground display and taps on a device.

## 3. Manual steps (not doable from the repo)

- App Store Connect / Google Play / RevenueCat setup exactly as 03 §2 (products, one subscription group, intro offers, **Family Sharing OFF**, webhook, restore behaviour "Keep with original App User ID").
- Xcode: enable the **In-App Purchase** capability on the Runner target.
- `.env`: `REVENUECAT_APPLE_API_KEY=appl_…`, `REVENUECAT_GOOGLE_API_KEY=goog_…`. Without them the app runs, and paywalls show the "plans unavailable" state.
- Supabase: secrets, Vault secrets, `pg_cron`/`pg_net`, deploy order → `backend/SETUP.md` §8.
- Website: deploy `docs/v2_premium/web/*` (see its README), fill `<TEAM_ID>` (Xcode uses `Z9QVX24LLS`), Play signing SHA-256s, store ids.
- Log one sandbox RevenueCat REST response and check `normalize()` field names (03 §4).
- Turn on `premium_enabled` / `family_enabled` only once testers have the build (07 §5).

## 4. Client decisions still open

O1–O5 (00 §2) use the recommended values: free reciters `["alafasy","husary","minshawi"]` in `app_config.free_reciters` (O4, editable without a release), ISO-Monday weeks (O2), "all time" since joining (O5). Ramadan 2027 window is seeded as a placeholder in `app_config.ramadan_dates`. Lottie animations from the design team are not available yet: the paywall/welcome animations use `flutter_animate` on the Figma images (lantern swing + glow, star pop + shimmer) and respect Reduce Motion.

## 5. Known gaps

- Android Play Install Referrer (`/f/{code}` → pre-filled code after install) is not wired (needs a new package).
- Adhkar reminder taps open the adhkar list, not the exact subcategory (ids are generated by the DB).
- `fn_family_leaderboard` uses `created_at` windows in the viewer's timezone (per spec); members in very different timezones may see "today" boundaries that differ from their own day.
- RevenueCat GDPR erasure on account deletion (02 R8.4, optional) is not implemented.
