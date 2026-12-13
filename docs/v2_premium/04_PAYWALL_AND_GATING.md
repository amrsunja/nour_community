# 04 — Paywalls, Premium Gate, Banner, End-of-Onboarding Paywall

Phase **P4** (depends on P3). Design source: Figma "Nour community" → page *Screens V2* → *Paywall & upsell*. **Pixel-match Figma** for layout, colours and typography (via `UITheme` tokens). This document defines the behaviour.

---

## 1. Screens

| Screen | Route (`RoutePaths`) | Opened from |
|---|---|---|
| Main paywall | `paywall` (query `?ctx=<PaywallContext>`) | Onboarding end, home banner, Settings, Family entry, deep link `/premium` |
| Contextual paywall: Dua Wall | same page, `ctx=dua_wall` | Tap "Post a dua" while free (Dua Wall is built in the second quote) |
| Contextual paywall: Reciters | same page, `ctx=reciter` | Tap a Premium reciter while free |
| Premium welcome | `premium-welcome` (`?plan=`) | After a confirmed purchase |
| Subscription management | `settings/subscription` | Settings |

**One `PaywallPage`** with a `PaywallContext` parameter. The context changes the **header** (illustration, title and subtitle) and the analytics, never the purchase logic:

```dart
enum PaywallContext { onboarding, homeBanner, settings, duaWall, reciter, widget, family, deepLink }
```

All routes are `CustomRoute`s with a fade or slide-up transition (`fullscreenDialog`-like). Closing pops back to where the user was.

## 2. Main paywall content (top to bottom)

1. **Close button (X)**, top-start (RTL aware), visible **immediately** and at least 44×44 pt. Apple rejects hidden or delayed close buttons.
2. Animated illustration (Lottie) + context title + subtitle.
3. Benefits list (3–5 rows with icons), with the context's benefit first.
4. **Three offers**, as selectable cards:
   - Premium annual: **pre-selected**, "Best value" badge, savings % computed from store prices: `round((1 - annual / (monthly * 12)) * 100)`.
   - Premium monthly.
   - Family annual: "Up to 5 people" badge; shows the launch price when the store returns an intro offer (`69,99 € first year, then 89,99 €/year`).
5. Trial line: "7 days free, then 59,99 €/year". Show it **only** when the selected product has an eligible free-trial intro offer:
   - iOS: `Purchases.checkTrialOrIntroductoryPriceEligibility([...])` must return eligible;
   - Android: the product carries a free-trial phase.
6. Main CTA: "Start my free week" when a trial is eligible, otherwise "Continue". Use a single primary button.
7. "Cancel anytime" (as in Figma) + reminder line "You'll be reminded before the trial ends". **Only show the reminder if we implement the reminder**; see §8.
8. Footer links: **Restore purchases** · **Terms of Use** · **Privacy Policy** (existing website pages on nour-community.com).
9. Legal fine print, required by Apple 3.1.2 and Google: subscription name, length, price per period, auto-renewal unless cancelled at least 24 h before the period ends, and how to manage or cancel in store settings.

**Pricing display rules (store review critical):**
- Use **only** `StoreProduct.priceString` and the intro price strings from RevenueCat. Never format prices ourselves from hardcoded numbers.
- The **billed amount** ("59,99 €/year") must be the most prominent price. A per-month equivalent ("4,99 €/month") may appear only smaller and secondary.
- Fill the period labels from the product's subscription period, localized.

## 3. States

| State | UI |
|---|---|
| Loading offerings | Skeleton cards (`shimmer`), CTA disabled. Offerings are **prefetched** by `PremiumPresenter.start()` so this is usually instant. |
| Offerings failed (offline or store error) | Message + Retry. Close is still available. Never show a broken paywall. |
| Purchasing | CTA shows a spinner. Offers and close are disabled while the store sheet is up; back is disabled. |
| Activating (purchase OK, server pending) | Full-width "Activating your Premium…" with an animation; see 03 §7.5. |
| Already Premium (stale navigation) | Immediately replace with the welcome screen or pop. |
| Mosque account | Paywall never reachable: entry points are hidden and the route pops. |
| `premium_enabled = false` | Entry points are hidden; a deep link to the paywall shows "Coming soon" and pops. |

## 4. End-of-onboarding paywall

Goal: the user finishes onboarding, understands what Premium brings and can start the trial immediately. They see it **once in their life**.

### 4.1 Sequence (worshipper profile only)

```
OnboardingScreen9 (name / gender) → markOnboardingCompleted()
  → if shouldShowOnboardingPaywall:
        fn_mark_onboarding_paywall_shown()          // BEFORE showing: never shown twice, even after crash/reinstall
        nav.toPaywall(ctx: onboarding, replaceStack: Home underneath)
          ├─ user starts trial → if anonymous → SignIn (required) → purchase → Welcome → Home
          └─ user closes      → Home (no SignIn prompt right after a "no": one ask at a time)
     else:
        nav.toHome(openSignIn: email == null)        // unchanged current behaviour
```

### 4.1.1 Premium reciter picked during onboarding ("choose now, unlock at the end")

- The onboarding never opens `PaywallRoute`: it lives under Home behind `AuthGuard`, which bounces an
  incomplete onboarding back to `OnboardingRoute` (splash flash, lost position). `PremiumGateController.run`
  returns `false` while `!profile.onboardingCompleted`.
- On the reciter step, a free user can pick a Premium reciter through `PremiumReciterPickSheet`
  ("<Reciter> is a Premium voice — choose him now, start your free trial at the end, nothing to pay today").
- The pick is stored as the **reciter wish** (`reciterWishProvider`, SharedPreferences). The favourite stays a
  free reciter. The wish grants nothing: it is UX only (soft gate, §5.3).
- A wish brings the end-of-onboarding paywall back even if `onboarding_paywall_shown_at` is already set.
  The paywall then leads with it (title, "Your journey" card, trial timeline Today → reminder → billing).
- As soon as the server confirms Premium (`isPremiumProvider`, from any paywall), the wish becomes the
  favourite and is cleared. Declining keeps the wish; Settings › Favourite reciter labels it "Your pick",
  and any explicit choice there replaces it. Logout / account deletion clear it.

The paywall is the last thing after onboarding. Don't add any onboarding step in this project; the widgets step comes with the widgets project.

### 4.2 `shouldShowOnboardingPaywall`

All of these must be true:
- `appConfig.premium_enabled && appConfig.onboarding_paywall_enabled`. The second flag is a new key, default `true`.
- `!isPremium`, i.e. not already subscribed, including through a family.
- `profile.onboardingPaywallShownAt == null`.
- `profile.accountType == 'user'`.
- Offerings were loaded within 2 s. Otherwise skip the paywall silently (never block onboarding), **and don't mark it shown**.

### 4.3 Backend

Migration `..._premium_onboarding_paywall.sql`:

```sql
alter table public.profiles add column if not exists onboarding_paywall_shown_at timestamptz;

create or replace function public.fn_mark_onboarding_paywall_shown()
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  perform set_config('nour.trusted', 'on', true);
  update public.profiles set onboarding_paywall_shown_at = coalesce(onboarding_paywall_shown_at, now())
   where id = auth.uid();
  perform set_config('nour.trusted', 'off', true);
end $$;
revoke all on function public.fn_mark_onboarding_paywall_shown() from public, anon;
grant execute on function public.fn_mark_onboarding_paywall_shown() to authenticated;
```

Add a guard so clients can't reset the column directly. Either extend the existing profile column-guard trigger or add a new BEFORE UPDATE trigger: when `not is_trusted_context()` and the column changed, `raise exception 'forbidden_column'`.

Add `onboardingPaywallShownAt` to `ProfileModel` (`fromJson` / `copyWith`).

## 5. Premium gate (single mechanism)

### 5.1 Registry: `features/premium/domain/premium_features.dart`

```dart
enum PremiumFeature {
  duaWallPost(paywall: PaywallContext.duaWall, gate: GateType.hard),        // RLS on insert (second quote)
  premiumReciter(paywall: PaywallContext.reciter, gate: GateType.soft),     // audio on public CDN
  premiumWidgets(paywall: PaywallContext.widget, gate: GateType.soft),      // reserved: widgets project (next)
  familyHub(paywall: PaywallContext.family, gate: GateType.hard);           // family RPCs check server-side
  const PremiumFeature({required this.paywall, required this.gate});
  final PaywallContext paywall;
  final GateType gate;
}
```

Every Premium feature, now and in the second quote, **must** be declared here. Grep-ability is a requirement: `PremiumFeature.` must be the only way the app checks Premium for a feature.

### 5.2 API

```dart
// Declarative
PremiumGate(
  feature: PremiumFeature.premiumReciter,
  builder: (context, isUnlocked) => ReciterTile(locked: !isUnlocked, ...),
);

// Imperative: open the contextual paywall and continue the action after purchase
await ref.read(premiumGateProvider).run(
  context,
  PremiumFeature.duaWallPost,
  onAllowed: () => nav.toPostDua(),
);
```

`run()`:
1. If `isPremiumProvider` → `onAllowed()`.
2. Else if `canSellPremiumProvider` → open the paywall with `feature.paywall`; if the paywall result is `purchased` → `onAllowed()`.
3. Else → show the "Coming soon" sheet.
4. Log `premium_gate_blocked {feature}` when blocked.

### 5.3 Hard vs soft gates

- **Hard gate (server):** the backend rejects free users. RLS uses `fn_current_user_is_premium()`, and RPCs check `fn_is_premium(auth.uid())`. The client gate is UX only.
- **Soft gate (client only):** used where content is public (reciter audio from the `quran` package CDN) or local (widgets). This is acceptable and documented. Don't pretend it's secure, and don't spend effort obfuscating it.

### 5.4 Expiry without broken screens (quote: "perd l'accès proprement")

- **Never** kick a user out of a screen mid-action. The current action finishes (for example, the current audio track keeps playing); the **next** gated action shows the paywall.
- **Reciters:** add `isPremium` to `ReciterType` (`core/utils/enums/reciter_type.dart`). The free list comes from `app_config.free_reciters` (default `["alafasy", ...]`; client to confirm the 3 free reciters, decision O4). If the saved favorite is Premium and the user is free:
  - **playback** falls back to the default free reciter;
  - **show a one-time info sheet**: "<Reciter> is a Premium reciter. Playing with Alafasy instead." with a "See Premium" action;
  - **keep the saved choice** (local `favorite_reciter`) so it comes back when they resubscribe.
- **Widgets** (widgets project, next): a Premium widget will show a "Unlock with Premium" state that deep-links to `/premium?ctx=widget`. Nothing to build now.
- **Family members:** when the owner's subscription ends, the member's app shows a one-time sheet "Karim's Family Pack has ended", with "Get Premium" and "Leave family" buttons (see 05 §4.3).

## 6. Premium home banner

- Location: `features/dashboard/ui/pages/dashboard_page.dart`, below the streak card and above the quick actions. Follow Figma.
- Visible when: `canSellPremium && !isPremium && accountType == user`, and not dismissed in the last **7 days**. The dismiss timestamp is stored locally in the SQLCipher `settings` table under key `premium_banner_dismissed_at`.
- Tap → paywall `ctx=homeBanner`. The close icon dismisses it for 7 days.
- For Premium users the slot is empty (no "thank you" banner). For family members with a billing issue on the owner side, show nothing; the owner handles it.

## 7. Premium welcome screen

- Shown once after a confirmed purchase (server-confirmed Premium).
- Celebration animation (Lottie) + haptic (`HapticFeedback.mediumImpact`).
- Content depends on the plan:
  - **Solo:** the list of unlocked features, then CTA "Start exploring" → pop to the origin. If opened from a gate, the gated action continues.
  - **Family:** "Your Family Pack is active" + CTA **"Invite my family"** → Family hub, invite sheet (05 §6).
- Analytics: `premium_welcome_viewed {plan, is_trial}`.

## 8. Trial reminder (recommended, small)

Apple recommends reminding users before a trial converts. We get `period_type = trial` and `expires_at`:
- Schedule a **local notification** 2 days before `expiresAt` when the status is a trial and `willRenew`: "Your free week ends in 2 days. You'll be charged 59,99 € on <date>. Manage anytime in Settings."
- Cancel it when the status changes.
- Use the existing `flutter_local_notifications` service.

If the client doesn't want it, remove the reminder line from the paywall (§2.7).

## 9. Animations (part of the quote)

Use only `flutter_animate` and `lottie`, which are already dependencies.

| Element | Animation | Timing |
|---|---|---|
| Paywall entrance | Staggered fade + slide-up (16 px) of the header, benefits and offers | 350 ms each, 60 ms stagger, `Curves.easeOutCubic` |
| Illustration | Lottie loop (asset from the design team), plays once fully then loops softly | — |
| Offer selection | Card scale 1.0→1.02, border colour tween, check icon scale-in | 200 ms |
| Price or trial line change | `AnimatedSwitcher` cross-fade | 200 ms |
| CTA | Subtle shimmer every 4 s while idle (stops after the first tap) | — |
| Welcome | Confetti / light-burst Lottie + feature rows staggered | 1.2 s total |

Rules:
- Respect **Reduce Motion**: when `MediaQuery.of(context).disableAnimations` is true, use plain fades with no Lottie loops.
- Keep 60 fps on a mid-range Android device: no `Opacity` over large subtrees (use `FadeTransition`), and Lottie files under 150 KB.
- RTL: slides mirror horizontally where relevant; layout uses `EdgeInsetsDirectional`.

## 10. Localization keys (all 11 ARBs)

The prefix is `paywall_*` or `premium_*`. Minimum set:

```
paywall_title_default, paywall_title_dua_wall, paywall_title_reciter, paywall_title_family, paywall_subtitle_*,
paywall_benefit_dua_wall, paywall_benefit_reciters, paywall_benefit_widgets, paywall_benefit_family,
paywall_offer_monthly, paywall_offer_annual, paywall_offer_family, paywall_badge_best_value, paywall_badge_save(percent),
paywall_badge_family_people, paywall_trial_then(price, period), paywall_intro_then(introPrice, price),
paywall_cta_start_trial, paywall_cta_continue, paywall_cancel_anytime, paywall_restore, paywall_terms, paywall_privacy,
paywall_legal_autorenew, paywall_activating, paywall_activation_delayed, paywall_offers_error,
premium_welcome_title_solo, premium_welcome_title_family, premium_welcome_cta_explore, premium_welcome_cta_invite,
premium_banner_title, premium_banner_cta, premium_coming_soon, premium_reciter_fallback(reciter, fallback),
premium_ended_title, premium_billing_issue,
settings_subscription_*, error_api_purchase_pending, error_api_already_subscribed, error_api_purchase_owned_by_other_account,
error_api_store_unavailable, error_api_purchases_not_allowed, error_api_purchase_failed, error_api_account_required
```

## 11. Analytics events (`analytics_events.dart`)

| Event | Params |
|---|---|
| `paywall_viewed` | `context`, `offering_id` |
| `paywall_package_selected` | `context`, `package` |
| `paywall_purchase_started` | `context`, `package`, `is_trial` |
| `paywall_purchase_succeeded` | `context`, `package`, `is_trial` (fired when the **server** confirms) |
| `paywall_purchase_cancelled` / `paywall_purchase_failed` | `context`, `package`, `error_code` |
| `paywall_closed` | `context`, `seconds_visible` |
| `paywall_restore_tapped` / `paywall_restore_result` | `result` (`restored` / `none` / `other_account`) |
| `premium_banner_viewed` / `premium_banner_tapped` / `premium_banner_dismissed` | — |
| `premium_gate_blocked` | `feature` |
| `premium_welcome_viewed` | `plan`, `is_trial` |

Revenue analytics come from the RevenueCat dashboard. Don't send prices or revenue to Firebase.
