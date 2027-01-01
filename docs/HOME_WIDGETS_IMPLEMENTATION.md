# Home-screen widgets: implementation guide

**Audience:** the Claude agent implementing this feature.
**Scope:** native iOS and Android home-screen widgets for the Nour Flutter app, starting with the prayer-time widget.
**Written:** 26 December 2026, against branch `premium-features`.

Read first, in this order: `CLAUDE.md`, `docs/v2_premium/01_CONVENTIONS.md`, `docs/v2_premium/02_SECURITY_RULES.md`, `docs/v2_premium/04_PAYWALL_AND_GATING.md` (§5) and `docs/v2_premium/06_DEEPLINKS_TOOLS.md`.

Items marked **[verify]** come from platform knowledge and have not been tested in this project. Check them on a device before relying on them.

---

## 1. What we are building

### 1.1 Widgets and access

| Widget | Size | Access | Phase |
|---|---|---|---|
| Next prayer | Small (iOS `systemSmall`, Android 2×2) | **Free for everyone** | 1 |
| Next prayer | Medium, Large | Premium | 2, once the owner supplies mockups |
| Ayah of the day, tasbih, streak | Various | Premium | Later; not part of this work |

**The small prayer widget is free. Never show it a lock, a paywall link or any Premium text.**

Phase 1 also delivers the shared Premium gate and its two state views (§8), so that Phase 2 only adds layouts. In Phase 1 those views are reachable from native previews and tests, not from a shipped widget.

If the owner has not supplied medium and large mockups, stop after Phase 1. Do not invent those layouts.

### 1.2 Who designs what

| View | Design source |
|---|---|
| Next prayer, small, all five prayers | **Mockup images attached by the owner.** Match them. |
| "Unlock with Premium" | **You design it**, following §8.2 |
| "Open Nour" (data missing or out of date) | **You design it**, following §8.3 |

If the mockup images were not attached to your task, ask for them before building the layout.

### 1.3 Out of scope

- Lock-screen widgets, Live Activities, Dynamic Island, Apple Watch and Wear OS
- Interactive buttons inside widgets
- The widget setup screen and the onboarding widget step
- Any backend change: none is needed
- Refactoring prayer, premium or notification code beyond what §5 asks for

---

## 2. Architecture

Widgets cannot be written in Flutter. They run outside the app, without a Flutter engine, so the UI is native on each platform.

**Core rule: Flutter decides, native draws.** Dart computes the prayer times, resolves the mosque schedule, translates the strings and reduces the Premium status to a simple rule. Native code reads one JSON document, picks what applies now and renders it.

```mermaid
flowchart LR
  A[Prayer calculation] --> D[HomeWidgetsPresenter]
  B[Principal mosque schedule] --> D
  C[Premium status from server] --> D
  L[App language] --> D
  D --> E[One JSON snapshot]
  E --> F[(iOS: App Group UserDefaults)]
  E --> G[(Android: SharedPreferences)]
  F --> H[WidgetKit + SwiftUI]
  G --> I[Glance + Kotlin]
  H --> J[Tap: https link]
  I --> J
  J --> K[DeepLinksServices.open]
```

Consequences to preserve:

- **Do not port the prayer calculation to Swift or Kotlin.** Two implementations would eventually disagree with the app and its notifications.
- **Widgets make no network calls** and never read the SQLCipher database, Supabase or RevenueCat.
- **Widgets never request location.**
- **Widgets keep working offline** for as long as the snapshot covers.

---

## 3. What already exists

Paths are relative to `nour_app/lib/src/` unless stated otherwise.

| Need | Existing code |
|---|---|
| Prayer times for N days | `IslamicTools.getUpcomingPrayerTimes` in `core/utils/islamic_tools/islamic_tools.dart` |
| Location without a live fix | `GeolocatorTools.positionForScheduling()` |
| Mosque schedule for a day | `MyMosquesState.effectiveDayFor(date)` and `MosquePrayerDayModel` |
| Reference for merging mosque and computed times | `PrayerTimesPresenter._recompute` in `features/tools/ui/state_management/prayer_times_provider.dart` |
| Premium status | `premiumProvider`, `isPremiumProvider`, `PremiumStatusModel` |
| Premium feature entry | `PremiumFeature.premiumWidgets`, a soft gate mapped to `PaywallContext.widget` |
| Paywall link | `https://nour-community.com/premium?ctx=widget` |
| Widget link | `https://nour-community.com/widget/{kind}`, parsed as `WidgetTarget`, currently opens Home |
| Prayer names and caption | `notifications_prayer_*` and `dashboard_next_prayer`, already in all 11 ARB files |
| Artwork | `nour_app/assets/images/prayer_time_{fajr,duhr,asr,maghrib,isha}.png` (note the spelling `duhr`) |
| Colours | `core/design_system/src/tokens/colors/ui_colors_token.dart` |

Project facts:

- App ID on both platforms: `com.nourcommunity.nour`
- iOS deployment target 15.0; the app uses `SceneDelegate` and CocoaPods
- Android minSdk 24, compileSdk and targetSdk 36, Kotlin 2.2.20, AGP 8.11.1
- The Android manifest already declares `USE_EXACT_ALARM`, `SCHEDULE_EXACT_ALARM` and `RECEIVE_BOOT_COMPLETED`

---

## 4. Shared snapshot

### 4.1 Bridge

Use [`home_widget`](https://pub.dev/packages/home_widget) `0.11.0`, pinned exactly like the other recently added packages. It provides shared storage, widget reloads and Android exact-time updates. It requires Flutter 3.38.1 or later, which this project meets.

| Constant | Value |
|---|---|
| App Group | `group.com.nourcommunity.nour` |
| Storage key | `nour_widgets_snapshot` |
| iOS widget kind | `NourPrayerWidget` |
| Android receiver | `com.nourcommunity.nour.widgets.PrayerSmallWidgetReceiver` |

Store everything under **one key as one JSON string**, so a widget can never read half of an update.

### 4.2 Format

```json
{
  "v": 1,
  "generatedAt": 1798278000000,
  "locale": "en",
  "rtl": false,
  "strings": {
    "nextPrayer": "Next prayer",
    "unlockTitle": "Prayer times at a glance",
    "unlockCta": "Unlock with Premium",
    "refreshTitle": "Your prayer times need a refresh",
    "refreshCta": "Open Nour"
  },
  "premium": {
    "active": true,
    "accessUntil": 1800000000000,
    "onExpiry": "refresh"
  },
  "prayers": [
    {
      "slot": "maghrib",
      "name": "Maghrib",
      "at": 1798300800000,
      "label": "17:00",
      "iqama": 0,
      "utcOffsetMin": 60,
      "source": "computed"
    }
  ]
}
```

The values above are examples only.

| Field | Meaning |
|---|---|
| `v` | Schema version. Native code treats an unknown version as "needs refresh". |
| `at` | Absolute instant in epoch milliseconds. Drives the countdown and transitions. |
| `label` | The time as displayed, 24-hour `HH:mm`, as in the app. For a mosque it is the mosque's wall-clock time. |
| `iqama` | Minutes shown as `+N`. Hide the badge when it is `0`. |
| `utcOffsetMin` | UTC offset at `at`, in the timezone used to build `label`. Used in §4.4. |
| `source` | `computed` or `mosque`. |
| `premium.accessUntil` | When native code stops treating the user as Premium. `null` means no end date. |
| `premium.onExpiry` | View to show after that date: `locked` or `refresh`. |

`prayers` is sorted by `at` and covers **30 days** starting today, about 150 rows. Keep today's past prayers: they are harmless and native code skips them.

**Privacy.** Never put a user ID, email, coordinates, token, plan, price or family information in the snapshot.

### 4.3 Premium rule

Compute it in Dart, in a pure function with unit tests. Native code only compares dates.

| Status | `active` | `accessUntil` | `onExpiry` |
|---|---|---|---|
| Not Premium | `false` | `null` | `locked` |
| Premium, no expiry date | `true` | `null` | `refresh` |
| Premium, `willRenew == false` | `true` | `expiresAt` | `locked` |
| Premium, `willRenew` true or unknown | `true` | `expiresAt` + 7 days | `refresh` |

Why there are 7 extra days: a subscription can renew while the app stays closed. The widget would then hold the old expiry date and lock out a paying user. After the margin it asks the user to open Nour, which refreshes the status. It does not ask them to buy again.

Do not reuse the 72-hour limit of `CachedPremiumStatus` here. A user who relies on the widget may not open the app for several days.

This is a **soft gate**, as documented in `04_PAYWALL_AND_GATING.md` §5.3. The server remains the only authority for access to anything it stores or computes.

### 4.4 State resolution

Both platforms implement the same function, evaluated at a given instant and in this order:

1. Snapshot missing, unreadable or of an unknown version → **Refresh**
2. The widget size requires Premium:
   - `active` is false → **Locked**
   - `accessUntil` has passed → the view named by `onExpiry`
3. No prayer with `at` later than now → **Refresh**
4. The next prayer is `computed` and the device's UTC offset at `at` differs from `utcOffsetMin` → **Refresh**. The user has probably travelled, so the location is out of date.
5. Otherwise → **Prayer**

The small widget skips step 2 entirely.

In the Refresh state, use native fallback strings if the snapshot has none, for example just after installation. Put them in the native localisation files for all 11 languages.

---

## 5. Flutter side

### 5.1 Files

```
lib/src/features/home_widgets/
  data/
    home_widgets_repo.dart
    datasources/home_widgets_local_datasource.dart   # the only file importing home_widget
    models/home_widget_snapshot_model.dart           # Equatable, hand-written toJson
  domain/
    prayer_schedule_builder.dart                     # pure
    widget_premium_access.dart                       # pure, §4.3
  ui/state_management/home_widgets_provider.dart     # presenter and triggers
```

Follow the conventions: Riverpod 2 `StateNotifier`, `Failure.exceptionsCatcher` in the repo, `talker` for errors. A widget sync failure must never show a snackbar or block the app.

### 5.2 Building the schedule

- Use `positionForScheduling()`. It can still trigger the first system location prompt. Do not start a sync before the point where the app already asks for location, and check `hasLocationPermission()` or `hasStoredLocation()` first.
- For each day, prefer the principal mosque's schedule when it exists and `isEmpty` is false. Otherwise use computed times. Match the behaviour of `PrayerTimesPresenter._recompute`.
- Take `+N` from the mosque's `offsetFor(slot)` for mosque days and from `PrayerSettingsModel.displayOffsets` for computed days. The current computed default for Maghrib is `0`, although the mockup shows `+10`. **Keep the app's data; do not hardcode the mockup value.**
- `MyMosquesPresenter.init` currently requests 8 days. Change it to 30. The existing function `fn_my_mosque_prayer_days` already allows 30, so no migration is needed.
- Generate dates as `DateTime(y, m, d + i)`, not by adding 24-hour durations, which can skip or repeat a day around daylight-saving changes. `getUpcomingPrayerTimes` adds durations, so call `getPrayerTimesForDate` per day instead.

### 5.3 When to sync

- Cold start, after the settings and notifications have been initialised in `app.dart`
- App resume
- Premium status change, including a purchase or restore
- Principal mosque or its schedule change
- Calculation method, location or app language change
- End of session (§5.5)

Debounce triggers by about 500 ms and run one sync at a time. Skip the write when nothing but `generatedAt` changed, **except** once a day, so the 30-day window keeps moving.

After each write: call `HomeWidget.updateWidget`, then on Android call `scheduleWidgetUpdates` (§7.3).

### 5.4 Do not overwrite good data with loading states

These are the easiest bugs to introduce:

- `premiumProvider` starts as `free` while it loads. Do not write `active: false` until the server has answered, or a usable cache was applied. Until then, keep the `premium` section of the previous snapshot. If the server cannot be reached, keep it too.
- `MyMosquesPresenter.init` sets `loaded: true` with no principal mosque **even when the request failed**. An offline start therefore looks like "no mosque". Expose the failure in `MyMosquesState` (for example `loadFailed`) and, in that case, keep the previous snapshot's future mosque rows.
- The same applies when the mosque loads but its prayer days do not: `prayerDays` is null while `principal` is set.
- With no location available, keep the previous schedule. If there is none, write an empty `prayers` list.

Clear a section only when you know its new value.

### 5.5 End of session

In `AuthPresenter._endSession`, in the success branch, write a snapshot with `active: false` and an empty `prayers` list, cancel the scheduled Android updates and reload the widgets. The next user must not see the previous user's mosque schedule or Premium access. A sync already in progress must not write afterwards: use a generation counter, as `PremiumPresenter` does.

Mosque accounts have no principal mosque as worshippers. Give them computed times if a location is known, and `active: false`.

### 5.6 Links

| State | URL |
|---|---|
| Prayer | `https://nour-community.com/widget/prayer` |
| Locked | `https://nour-community.com/premium?ctx=widget` |
| Refresh | `https://nour-community.com/widget/prayer` |

In `DeepLinksServices._navigate`, make `WidgetTarget('prayer')` open the prayer times page with `nav.toPrayerTimes()`. Other kinds still open Home. Update `test/core/routing/deep_link_target_test.dart` if parsing changes.

The existing `DeepLinkListener` receives these taps through `app_links`. **Do not add a second listener** with `HomeWidget.widgetClicked`, and do not add a `homeWidget` query parameter: the tap could be handled twice.

If the user is already Premium when they tap an outdated Locked view, the paywall link is ignored by design. The app opens, syncs and the widget unlocks.

### 5.7 Strings

Add the four new strings (`unlockTitle`, `unlockCta`, `refreshTitle`, `refreshCta`) to **all 11 ARB files** with a `home_widget_` prefix. Keep them short enough for a small widget. Reuse the existing keys for the prayer names and "Next prayer".

---

## 6. iOS

### 6.1 Target

Create a Widget Extension target named `NourWidgets`, in `ios/NourWidgets/`, in Swift and SwiftUI.

- Bundle ID: `com.nourcommunity.nour.NourWidgets`
- Deployment target: **iOS 16.0**. The app itself stays at 15.0; users on iOS 15 will not see the widget.
- No Live Activity and no configuration intent: use `StaticConfiguration`.
- Add the App Group entitlement to both `Runner` and `NourWidgets`. Keep the existing Runner entitlements unchanged.
- The extension's version and build number must match the app's (`FLUTTER_BUILD_NAME`, `FLUTTER_BUILD_NUMBER`).
- Do not link Flutter or any pod to the extension. It only reads `UserDefaults`.
- Add a `PrivacyInfo.xcprivacy` to the extension declaring `UserDefaults` with reason `1C8F.1` (App Group access).
- If Xcode reports a dependency cycle, move "Embed Foundation Extensions" above "Thin Binary" in Runner's build phases. **[verify]**

Call `HomeWidget.setAppGroupId` once at startup, before the first write.

### 6.2 Timeline

- Create the first entry for now, then one entry at each upcoming prayer time. Each entry shows the prayer that follows it.
- Cover the next **72 hours**, roughly 15 entries. Do not generate all 30 days, as each entry is rendered and stored by the system.
- Use the policy `.after(now + 24 h)`. The provider then rebuilds from the same snapshot, with no app launch and no network.
- For Premium sizes, add an entry at `accessUntil` when it falls inside the window.
- Add a final Refresh entry when the snapshot ends inside the window.

iOS chooses when it actually reloads a widget and applies a daily budget. Pre-built entries are what keeps the prayer correct. Never plan one entry per second or per minute for the countdown.

`placeholder` and `getSnapshot` for the widget gallery must return attractive sample data, not an empty state.

### 6.3 Countdown

Use `Text(timerInterval: now...target, countsDown: true)`, with monospaced digits and centred text. The system updates it without using the reload budget.

**Known difference from the mockup:** the system renders `1:22:12` or `22:12`, not `00 : 22 : 12`. Accept this; there is no supported way to get a live countdown in that exact format.

### 6.4 Appearance

- Put the artwork and its dark overlay inside `containerBackground(for: .widget)` on iOS 17 and later, with a normal background on iOS 16.
- Handle default margins explicitly so the artwork fills the widget.
- Check the tinted and clear Home Screen styles and StandBy. The system may remove the artwork there, so the text must stay readable on its own. Use `widgetRenderingMode` and `widgetAccentable`. **[verify]**
- Use `widgetURL` for the tap. A small widget has a single tap target.

---

## 7. Android

### 7.1 Setup

- Use Jetpack Glance. `home_widget` 0.11.0 already brings in `glance-appwidget` 1.2.0; do not add a different version.
- Enable `buildFeatures.compose` and apply `org.jetbrains.kotlin.plugin.compose` at the project's Kotlin version (2.2.20).
- Put the code in `android/app/src/main/kotlin/com/nourcommunity/nour/widgets/`.
- `PrayerSmallWidget` extends `GlanceAppWidget` and uses `HomeWidgetGlanceStateDefinition`. `PrayerSmallWidgetReceiver` extends `HomeWidgetGlanceWidgetReceiver`.
- In the `appwidget-provider` XML: 2×2 target cells, `resizeMode="none"`, `updatePeriodMillis="0"`, plus a description and a preview image. Resizing stays off so that the free widget cannot be stretched into a Premium size.
- Give each Premium size its own receiver in Phase 2.

### 7.2 Countdown

Glance has no countdown component that we have confirmed. Embed a `Chronometer` from a small XML layout with `AndroidRemoteViews`:

1. Call `setChronometerCountDown(id, true)` first (API 24, which is our minSdk).
2. Then call `setChronometer(id, SystemClock.elapsedRealtime() + (at - System.currentTimeMillis()), null, true)`.

The format is `22:12` or `1:22:12`, as on iOS. After zero the chronometer goes negative, which is why the next step matters.

### 7.3 Changing prayer on time

Call `HomeWidget.scheduleWidgetUpdates(times, qualifiedAndroidName: ...)` with every upcoming prayer time, the end of the data and, for Premium sizes, `accessUntil`. The plugin stores the list and arms one exact alarm at a time.

Register its receiver in the manifest, as the plugin does not do it:

```xml
<receiver
    android:name="es.antonborri.home_widget.HomeWidgetScheduledUpdateReceiver"
    android:exported="false">
    <intent-filter>
        <action android:name="android.intent.action.BOOT_COMPLETED" />
        <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
        <action android:name="android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED" />
    </intent-filter>
</receiver>
```

Also add a small receiver for `TIMEZONE_CHANGED` and `TIME_SET` that redraws the widget. The chronometer base depends on the clock, and step 4 of §4.4 depends on the timezone.

Do not add a periodic WorkManager job or a foreground service.

### 7.4 Appearance and tap

- Rounded corners: use the system widget radius on Android 12 and later. Check the result on older versions, where Glance's `cornerRadius` has no effect. **[verify]**
- Use the system font for the first version. Custom fonts are unreliable in widgets.
- For the tap, start `MainActivity` with an explicit intent, action `ACTION_VIEW` and the URL as data. `app_links` reads the intent's data. Test with the app closed and already open.
- Some manufacturers, such as Xiaomi, delay or block background alarms. Test on at least one such device if available, and report what you see.

---

## 8. Design

### 8.1 Prayer view, small

The attached mockups are the reference. From top to bottom, centred:

1. "Next prayer", light and semi-transparent
2. Prayer name, large, white, medium weight
3. Time in white, then `+N` dimmed beside it (hidden when 0)
4. Countdown

Background: the artwork for that prayer, filling the widget, with a dark overlay that fades to `#1A1A1A` at the bottom.

**Artwork.** The current files are 579×411. A small widget on a 3× iPhone needs about 510×510, so a square crop would be enlarged and look soft. Ask the owner for larger exports, ideally at least 1200×850, which would also suit Phase 2. Until then, use the current files and say so in the PR. Copy resized versions into the iOS asset catalogue and Android drawables; do not load them from Flutter assets. Keep them compact, as widget extensions have a tight memory limit.

**Text fitting.** Names vary a lot between languages. Limit each text to one line and let it shrink slightly. Never clip the time.

**Font.** The app uses Saans, but the bundled files are trial versions and `assets/fonts/Befonts-License.txt` says "Free for Personal Use". Use the system font in both widgets unless the owner confirms a commercial licence.

### 8.2 Locked view (your design)

- Tells the user what they get and that it needs Premium: `unlockTitle` and `unlockCta`
- Shows no real prayer time or countdown
- Suggested direction: dimmed artwork or the `bgPremiumBanner` gradient (`#2C271C` to `#221E15`), the existing `premium_crown.png` or `premium_star.png`, and a gold call to action (`textYellow` `#E8C570`, or the `bgPriYellow` gradient with black text)
- No price, no trial promise, no pressure
- The whole widget is the tap target; the call to action only looks like a button

### 8.3 Refresh view (your design)

- Calm and neutral. This is not an error and not a sales message.
- Shows `refreshTitle` and `refreshCta`
- Uses `bgPrimary` `#101010` or `bgSurface` `#1A1A1A`, white text, `textParagraph` (white at 60%) and a restrained gold accent
- **Contains no Premium wording**, because free users and paying users both see it

Define the colours once per platform in a small tokens file that names the matching `UIColorsToken` entry. Render both views for the owner's approval before merging.

### 8.4 Languages and accessibility

- Use the snapshot's `locale` and `rtl`, not the device's: Nour has its own language setting. Apply the layout direction explicitly.
- Check Arabic and Urdu in right-to-left, and Bengali and Russian for text length and glyphs.
- Keep `HH:mm`, `+N` and the countdown left-to-right inside right-to-left layouts.
- Give the widget one clear spoken label, for example "Next prayer, Maghrib, 17:00". Do not announce every second.
- Check large text sizes and contrast over every artwork, Asr in particular.

---

## 9. Pitfalls

| Pitfall | Prevention |
|---|---|
| Paying user locked out after a silent renewal | 7-day margin, then "Open Nour" (§4.3) |
| Premium lost at each cold start | Never write a loading state (§5.4) |
| Mosque times replaced by computed ones when offline | Expose the load failure (§5.4) |
| Wrong times after travelling to another timezone | UTC offset check (§4.4) |
| Travel within one timezone | Not detectable. Times update when the app is next opened. Accept it. |
| Android countdown running below zero | Exact updates at each prayer (§7.3) |
| Widget still in the old language | Sync on language change (§5.3) |
| Previous user's data after logout | Clear on session end (§5.5) |
| Tap handled twice | `app_links` only (§5.6) |
| iOS widget always in the Refresh state | App Group missing from one of the two targets or from the provisioning profile |

A widget cannot be hidden from non-Premium users in the iOS gallery. For Premium sizes, the Locked view is the intended behaviour.

---

## 10. Tests

**Dart unit tests**

- Premium rule: every row of §4.3
- Schedule: mosque days, computed fallback, a missing mosque day, `+N` values, sorting, a daylight-saving change, month end
- Snapshot JSON: exact format, and no personal data
- Loading and failed states keep the previous sections
- Logout during a sync does not restore old data
- `/widget/prayer` and `/premium?ctx=widget` parsing

**Native unit tests**

Test the state resolution of §4.4 on both platforms with the **same JSON fixtures**: valid, empty, corrupt, unknown version, ended schedule, timezone mismatch, free, active, within the margin, expired with each `onExpiry`. Test timeline entries on iOS as well.

**Manual checks, on both platforms**

- [ ] All five prayers match the mockups
- [ ] The widget moves to the next prayer with the app closed
- [ ] Isha moves to the next day's Fajr
- [ ] Tap opens the prayer times page, with the app closed and open
- [ ] Airplane mode, device restart, clock and timezone change
- [ ] Mosque selected, changed and removed
- [ ] App language change, including Arabic and Urdu
- [ ] Logout, then login with another account
- [ ] A free account never sees a lock on the small widget
- [ ] Locked and Refresh views, through previews
- [ ] iOS 16, 17 and a recent version, including tinted and clear styles
- [ ] Android 8, 12 and 14 or later

Run `flutter analyze`, `flutter test` and a **release** build on each platform. In the PR, state clearly what was not tested.

---

## 11. Delivery

1. Confirm the base branch with the owner. The Premium code this work depends on was on `premium-features`, ahead of `origin/develop`, when this guide was written. Work on `feat/home-widgets`; never push directly to `develop` or `main`.
2. Snapshot, premium rule and schedule builder in Dart, with tests.
3. Sync triggers, session end and deep link.
4. iOS small widget.
5. Android small widget.
6. Locked and Refresh views, sent to the owner as screenshots.
7. Manual checks, then the PR.
8. Phase 2 (medium and large) only once mockups are supplied.

Leave unrelated local changes alone, such as the version bump in `pubspec.yaml`.

### Needed from the owner

- [ ] Mockup images for the small widget
- [ ] Larger artwork exports for the five prayers
- [ ] In the Apple Developer account: the App Group, the extension's App ID and updated provisioning profiles, if automatic signing cannot create them
- [ ] Approval of the Locked and Refresh designs
- [ ] The Saans licence, if the brand font is wanted in the widgets
- [ ] Mockups for medium and large before Phase 2
- [ ] A decision on the paywall copy. It already advertises "Premium widgets" with "Adhkar and prayers on your home screen", but Phase 1 ships only a free widget. Do not release that claim before a Premium widget exists.

### Done when

- The small prayer widget works on iOS and Android, is free and matches the mockups within the limits stated in §6.3.
- It stays correct for days without opening the app.
- The Premium gate and both state views are implemented, tested and approved.
- Every item of §10 has passed, or is reported as not tested.

---

## References

- [home_widget](https://pub.dev/packages/home_widget)
- [WidgetKit: keeping a widget up to date](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date)
- [Jetpack Glance releases](https://developer.android.com/jetpack/androidx/releases/glance)
- [RemoteViews reference](https://developer.android.com/reference/android/widget/RemoteViews)
