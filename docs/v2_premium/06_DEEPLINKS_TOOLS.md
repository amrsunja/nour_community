# 06 — Deep Links Rework & Tools Screen Fix

Phase **P5**. It can be developed in parallel with P3/P4. Family invitations (P7) depend on §1–§2.

> **Out of scope:** the onboarding widgets step was removed from this project. It moves to the **native home-screen widgets** project, which starts right after Premium.

---

## 1. Deep links: current state (as of the analysis)

- `DeepLinksServices` (`core/routing/deep_links_services.dart`):
  - handles `nour://mosque/...`, `nour://mosque-admin` and the `https://nour-community.com/...` equivalents;
  - queues links until the user is authenticated (`open()` / `flushPending()`);
  - is called **only** by push taps (`PushPresenter._handleOpened`) and one mosque admin page.
- **There is no OS link listener.** `app_links` is only a transitive dependency (via `supabase_flutter`), and `deepLinkBuilder` in `app.dart` is commented out.
- Flutter's built-in deep linking isn't disabled. An OS link can therefore reach auto_route **directly as a raw path**, bypassing `DeepLinksServices`. Verify on a device; either way, this must be disabled.
- iOS `Runner.entitlements` already has `applinks:nour-community.com` and `webcredentials:nour-community.com`. Android has an `autoVerify` intent filter for `nour-community.com`.
- **Neither `apple-app-site-association` nor `assetlinks.json` is in this repo.** They must be hosted on the website (§2.4).
- Local notification taps (prayer and adhkar reminders) have **no tap handler** (`onDidReceiveNotificationResponse` is missing).
- `ShareServices` already builds `https://nour-community.com/<RoutePaths…>` links for ayah, hadith, adhkar and mosque.

## 2. Target design: one scheme, one entry point

### 2.1 Rules

1. **Canonical links are `https://nour-community.com/<path>`**: universal links on iOS, verified app links on Android. Use them everywhere: shares, QR codes, push `data.link`, invites.
2. `nour://` stays **only** for the Stripe redirect (`nour://stripe-redirect`) and for backward compatibility with old push payloads (`nour://mosque/...`). Don't create new `nour://` links.
3. **Every** link source goes into **one function**, `DeepLinksServices.open(Uri uri, {DeepLinkSource source})`:
   - OS links (cold start + warm);
   - FCM push taps;
   - local notification taps;
   - home widget taps (added by the widgets project, next);
   - QR scans;
   - in-app links.
4. `open()` parses the URI into a typed target, then navigates through `NavigationServices`. **No other code navigates from a raw URL.**

### 2.2 Implementation

- **Disable Flutter's default deep linking:**
  - iOS `Info.plist`: `FlutterDeepLinkingEnabled` = `NO`.
  - Android `AndroidManifest.xml`, inside `.MainActivity`: `<meta-data android:name="flutter_deeplinking_enabled" android:value="false" />`.
- Add `app_links` as a **direct** dependency, pinned to the version compatible with `supabase_flutter`.
- Create `core/routing/deep_link_listener.dart`, started in `RootPage` after auth bootstrap (where `flushPending()` already runs):
  ```dart
  final appLinks = AppLinks();
  final initial = await appLinks.getInitialLink();      // cold start
  if (initial != null) deepLinks.open(initial, source: DeepLinkSource.os);
  _sub = appLinks.uriLinkStream.listen((uri) => deepLinks.open(uri, source: DeepLinkSource.os));
  ```
  - The iOS app uses `FlutterSceneDelegate`. **Verify** that universal links reach `app_links` in both cold and warm starts. If they don't, forward `scene(_:willConnectTo:options:)` and `scene(_:continue:)` user activities to the plugin.
  - Make sure the Stripe redirect (`nour://stripe-redirect`) is still handled by `flutter_stripe` and ignored by `open()`.
- Local notifications: add `onDidReceiveNotificationResponse` (and `getNotificationAppLaunchDetails` for cold start) in `core/notifications/notifications_services.dart`, and route `payload` (a link) to `open()`. Prayer and adhkar reminders get payloads such as `https://nour-community.com/prayer-times` and `https://nour-community.com/adhkar/<id>`.

### 2.3 Target table (`DeepLinkTarget`, a sealed class)

| Path | Target | Auth needed | Notes |
|---|---|---|---|
| `/f/{code}` | `FamilyJoinTarget(code)` | linked account (queues + PendingFamilyInvite) | Validate the code format first; invalid → Home + toast. |
| `/family` | `FamilyHubTarget` | yes | |
| `/premium` (`?ctx=`) | `PaywallTarget(ctx)` | yes | Ignored for Premium users and mosque accounts. |
| `/mosque/{id}`, `/mosque/{id}/post/{pid}`, `/mosque/{id}/campaign/{cid}`, `?tab=` | existing | yes | Keep the current behaviour. |
| `/mosque-admin` | existing | mosque admin | |
| every path produced by `ShareServices` (ayah, hadith, adhkar, dua…) | existing pages | yes | Read `ShareServices` and `RoutePaths`; each must be handled, with a test per path. |
| `/prayer-times`, `/qibla`, `/dhikr`, `/quiz`, … | tool pages | yes | For notification and widget taps. |
| `/widget/{kind}` | `prayer` → `toPrayerTimes`; other kinds → Home | yes | Home-screen widget taps ([HOME_WIDGETS_IMPLEMENTATION.md](../HOME_WIDGETS_IMPLEMENTATION.md) §5.6). |
| anything else | Home | — | Log `deeplink_unhandled {path}` (path only, no query). |

Rules:
- Accept only hosts `nour-community.com` and `www.nour-community.com`, plus the `nour` scheme. Ignore everything else.
- **Never** run a state-changing action directly from a link. Links open screens, and the user confirms (for example, the Join button).
- If onboarding isn't completed, queue the link. It runs after onboarding, except `/f/{code}`, which is stored as `PendingFamilyInvite` (05 §6.4).
- Analytics: `deeplink_opened {target, source}`.

### 2.4 Website files (on the nour-community.com host, not in this repo)

> The website must serve these over **HTTPS, without redirects**, with `Content-Type: application/json`. Check what the site already serves first: `webcredentials` is already in the entitlements, so an AASA file may already exist. **Merge, don't overwrite.**

`https://nour-community.com/.well-known/apple-app-site-association`:

```json
{
  "applinks": {
    "details": [{
      "appIDs": ["<TEAM_ID>.com.nourcommunity.nour"],
      "components": [
        { "/": "/f/*",        "comment": "family invite" },
        { "/": "/family",     "comment": "family hub" },
        { "/": "/premium",    "comment": "paywall" },
        { "/": "/mosque/*" },
        { "/": "/mosque-admin" }
        /* + one entry per ShareServices / tool path from §2.3 */
      ]
    }]
  },
  "webcredentials": { "apps": ["<TEAM_ID>.com.nourcommunity.nour"] }
}
```

- **Allow-list only.** Never use `"/*"`. The legal pages (`/terms`, `/privacy`) are opened from the paywall and must stay on the web.

`https://nour-community.com/.well-known/assetlinks.json`:

```json
[{
  "relation": ["delegate_permission/common.handle_all_urls"],
  "target": { "namespace": "android_app", "package_name": "com.nourcommunity.nour",
              "sha256_cert_fingerprints": ["<PLAY_APP_SIGNING_SHA256>", "<UPLOAD_KEY_SHA256>"] }
}]
```

Android: narrow the existing `autoVerify` intent filter with `android:pathPrefix` / `android:pathPattern` entries matching the same allow-list.

### 2.5 `/f/{code}` web page (replaces deferred deep links)

A static page on nour-community.com, used **only when the app isn't installed**. When it is installed, the OS opens the app instead.

- Reads `{code}` from the path in JavaScript and validates it against `^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$`. Invalid → generic "This invite link is not valid".
- Shows:
  - the Nour logo;
  - "You've been invited to a Nour Family Pack";
  - the code in large text (`K7Q-2MX`) with a **Copy** button;
  - App Store and Google Play badges;
  - three steps: "1. Install Nour · 2. Open it and tap 'I have a family invite code' · 3. Enter K7Q-2MX".
- Detect the platform (user agent) to put the matching store badge first.
- **No API calls and no family data** (R5.5). Add `<meta name="robots" content="noindex">`. Localize at least en, fr and ar with `navigator.language` (RTL for ar).
- **Optional, Android only, free:** pass the code through the Play Install Referrer, as `https://play.google.com/store/apps/details?id=com.nourcommunity.nour&referrer=family_code%3DK7Q2MX`. On first launch, read it with an install-referrer package and pre-fill `PendingFamilyInvite`. This gives true deferred deep linking on Android with no third party. iOS has no equivalent, so the typed code is the reliable path there.

## 3. Tools screen fix

The quote says daily actions stay only on the dashboard, and the Tools screen keeps only tools.

- File: `features/tools/ui/pages/tools_page.dart`.
- **Remove** the tiles **Daily Ayah**, **Daily Dua** and **Daily Quiz**. They remain on the dashboard (`dashboard_quick_actions` / `_QuickActionCard` in `features/dashboard/ui/pages/dashboard_page.dart`).
- **Keep:** Dua Library, Qibla, Prayer Times, Zakat, Hijri Calendar, All Adhkar, plus any future tools.
- Routes for the daily pages stay (they are used by the dashboard, notifications and deep links). Only the tiles go.
- Delete ARB keys that become unused, in all 11 files, only if no other code uses them (grep first).
- Check the layout (grid spacing, empty rows) in LTR and RTL and on small screens.
