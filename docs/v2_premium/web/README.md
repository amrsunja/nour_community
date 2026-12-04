# Website files for deep links (docs/v2_premium/06 §2.4–§2.5)

These files are **not** served from this repo. Copy them to the nour-community.com host.

| File here | Serve at | Content-Type |
|---|---|---|
| `apple-app-site-association` | `https://nour-community.com/.well-known/apple-app-site-association` | `application/json` |
| `assetlinks.json` | `https://nour-community.com/.well-known/assetlinks.json` | `application/json` |
| `f/index.html` | every `https://nour-community.com/f/*` path (rewrite, not redirect) | `text/html; charset=utf-8` |

## Before deploying

1. **Fill the placeholders.**
   - `<TEAM_ID>`: the Apple Developer Team ID. The Xcode project currently uses `DEVELOPMENT_TEAM = Z9QVX24LLS`; confirm it's the team the App Store build is signed with.
   - `<PLAY_APP_SIGNING_SHA256>`: Play Console → Setup → App signing → "App signing key certificate" SHA-256.
   - `<UPLOAD_KEY_SHA256>`: the upload key SHA-256 (same page). It's only needed for internal or sideloaded builds signed with the upload key.
   - `<APP_STORE_ID>` in `f/index.html`: the numeric App Store id (`https://apps.apple.com/app/id<APP_STORE_ID>`).
2. **Merge, don't overwrite.** The app already has `webcredentials:nour-community.com`, so an AASA file may already exist on the site. Keep its existing `webcredentials` (and any other) keys and add or replace only the `applinks` block.

## Hosting rules

- HTTPS only, valid certificate, **no redirects** on the `.well-known` URLs. Apple's CDN and Android's verifier don't follow them. Check `http → https` and `www → apex` rules too.
- `Content-Type: application/json` for both `.well-known` files. The AASA file has **no** `.json` extension.
- No auth wall, no bot protection or geo-blocking on `/.well-known/*`. Apple fetches the file through its CDN (`app-site-association.cdn-apple.com`).
- Keep the AASA file under 128 KB.
- **Allow-list only.** Never add `"/*"`. The legal pages (`/terms-of-use`, `/privacy-policy`, `/about`) are opened from the app and the paywall and must stay on the web.
- The allow-list must match `DeepLinkTarget.parse` (`nour_app/lib/src/core/routing/deep_link_target.dart`) and the Android `autoVerify` intent filter in `AndroidManifest.xml`. Update all three together.
- Android verifies only the apex host (`nour-community.com`). If `www.nour-community.com` should also open the app, serve `assetlinks.json` there too (without a redirect) **before** adding the host to the manifest. Below Android 12, one host that fails verification disables the whole filter.

## `/f/{code}` page

- Rewrite `/f/*` to `f/index.html` and return 200. The page reads the code from the path in JavaScript. Also route `/F/*`, because QR scanners sometimes uppercase URLs.
- The page makes **no API calls** and shows no family data (R5.5). It has `noindex` and `no-referrer`, and a strict CSP: no external resources.
- **Exclude `/f/*` from site analytics, access logs and error tracking where possible.** The invite code is in the path.
- Store badges are plain links, ordered by platform (Google Play first on Android).
- The Google Play link carries `referrer=family_code%3D<CODE>` (Play Install Referrer). The app doesn't read it yet. That needs an install-referrer package and a first-launch hook that calls `PendingFamilyInviteStore.save`.
- The quoted button label in step 2 ("I have a family invite code") must match the app's onboarding link text in en, fr and ar.

## Verify after deploying

```sh
curl -sI https://nour-community.com/.well-known/apple-app-site-association   # 200, application/json, no Location header
curl -s  https://nour-community.com/.well-known/apple-app-site-association | python3 -m json.tool
curl -s  "https://app-site-association.cdn-apple.com/a/v1/nour-community.com"  # Apple CDN copy (can lag up to ~24-48 h)
curl -sI https://nour-community.com/.well-known/assetlinks.json              # 200, application/json
curl -s  "https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://nour-community.com&relation=delegate_permission/common.handle_all_urls"
```

On devices:

- Android: `adb shell pm get-app-links com.nourcommunity.nour` should show `nour-community.com: verified`. Re-run verification with `adb shell pm verify-app-links --re-verify com.nourcommunity.nour`.
- iOS: long-press a `https://nour-community.com/f/K7Q2MX` link in Notes → "Open in Nour". Test both cold start (app killed) and warm start.
