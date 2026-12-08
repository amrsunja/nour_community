# 09 — Store, RevenueCat & test setup (click-by-click)

Companion to 03 §2 and 07. Follow the parts in order: **A → B → C → D → E → F**.
Prerequisite: the Supabase part is done (migrations pushed, functions deployed, secrets set — `backend/SETUP.md` §8).

> Console menus get renamed from time to time. If a label below doesn't match exactly, look for the closest one; the **values** (ids, prices, durations) are what must match exactly.

Values used everywhere:

| What | Value |
|---|---|
| iOS bundle id / Android package | `com.nourcommunity.nour` |
| Premium monthly | iOS `nour_premium_monthly` · Android `nour_premium` + base plan `monthly` |
| Premium annual | iOS `nour_premium_annual` · Android `nour_premium` + base plan `annual` |
| Family annual | iOS `nour_family_annual` · Android `nour_family` + base plan `annual` |
| Prices | 9.99 € / month · 59.99 € / year · Family 89.99 € / year (69.99 € first year) |
| RevenueCat entitlements | `premium`, `family_owner` |
| RevenueCat offering | `default` |

---

## A. App Store Connect (iOS)

Site: <https://appstoreconnect.apple.com> — sign in with the account that owns the Nour app (Account Holder or Admin role).

### A1. Paid Apps agreement (without it, no product is ever returned, even in sandbox)
1. Home → **Business** (older UI: *Agreements, Tax, and Banking*).
2. Row **Paid Apps** → **View and Agree to Terms** → accept.
3. Same page: **Bank Accounts** → add the IBAN; **Tax Forms** → fill in (W-8BEN-E for a French company).
4. Wait until the Paid Apps status is **Active** (can take a few hours).
5. Optional but recommended (15 % commission): <https://developer.apple.com/app-store/small-business-program/> → Enroll.

### A2. Create the subscription group
1. **Apps** → **Nour** → left sidebar **Monetization** → **Subscriptions**.
2. Next to *Subscription Groups* click **+** (or **Create**).
3. **Reference Name**: `Nour Premium` → **Create**.
4. In the group page, section **App Store Localization** → **+** / **Create** → language **English (U.S.)** (add French and Arabic too):
   - Subscription Group Display Name: `Nour Premium`
   - App Name Display Options: *Use App Name*
   - **Save**.

### A3. Create the 3 subscriptions (repeat for each line)

| Reference Name | Product ID | Duration | Price (France) |
|---|---|---|---|
| Family Annual | `nour_family_annual` | 1 Year | 89.99 € |
| Premium Annual | `nour_premium_annual` | 1 Year | 59.99 € |
| Premium Monthly | `nour_premium_monthly` | 1 Month | 9.99 € |

For each one:
1. In the group, section **Subscriptions** → **+** (Create).
2. Enter **Reference Name** and **Product ID** exactly as in the table → **Create**. (The Product ID can never be changed or reused.)
3. On the product page:
   - **Subscription Duration** → choose the duration from the table.
   - **Availability** → **Set Up Availability** → select all countries → **Save**.
   - **Subscription Prices** → **Add Subscription Price** → country **France**, price from the table → **Next** → keep Apple's equalised prices for other countries → **Next** → **Confirm**.
   - **App Store Localization** → **+** → English (U.S.):
     - Display Name: `Premium Monthly` / `Premium Annual` / `Family Annual`
     - Description (max 45 chars): e.g. `All Nour Premium features` / `Premium for up to 5 people`
     - Add French and Arabic the same way.
   - **Review Information**: screenshot of the paywall (any 640×920+ screenshot; required before submission, not for sandbox) and a short note: "Open the app → Home banner or Settings → Subscription".
   - **Family Sharing**: leave it **OFF**. ⚠️ Never click *Turn On*: it can't be undone and would bypass our family logic.
   - **Save** (top right).
4. The status should move from *Missing Metadata* to **Ready to Submit**. Sandbox only returns products whose metadata is complete.

### A4. Order the levels (upgrade = higher level)
1. Back in the group page → **Edit Levels** (or drag the rows).
2. Order, top to bottom: **1.** Family Annual · **2.** Premium Annual · **3.** Premium Monthly → **Save**.

### A5. Introductory offers
For **Premium Monthly** and **Premium Annual**:
1. Product page → **Subscription Prices** → **+** (or *View all Subscription Pricing*) → tab **Introductory Offers** → **Set Up Introductory Offer**.
2. Countries: **all** → **Next**.
3. Start date: today · End date: **No End Date** → **Next**.
4. Type: **Free** · Duration: **1 Week** → **Next** → **Confirm**.

For **Family Annual**:
1. Same path → **Set Up Introductory Offer** → all countries → no end date.
2. Type: **Pay Up Front** · Duration: **1 Year** · Price: France **69.99 €** (accept the equalised prices) → **Confirm**.

> Reminder (decision O1): Apple gives **one** intro offer per group. Someone who already used the Premium trial won't get the 69.99 € Family launch price on iOS.

### A6. In-App Purchase key (RevenueCat needs it)
1. **Users and Access** → tab **Integrations** → **In-App Purchase** → **Generate In-App Purchase Key** (or **+**).
2. Name: `RevenueCat` → **Generate**.
3. **Download** the `.p8` file (only possible once — store it in your password manager).
4. Note the **Key ID** (shown in the row) and the **Issuer ID** (top of the page).

Optional (lets RevenueCat import products automatically): **Users and Access → Integrations → App Store Connect API → Team Keys → +**, name `RevenueCat`, access **App Manager** → download the `.p8`, note Key ID.

### A7. Sandbox tester
1. **Users and Access** → **Sandbox** (in the left menu, or tab *Sandbox Testers*) → **+**.
2. First/last name: anything · Email: an address that is **not** an existing Apple ID (e.g. `yourname+nour1@gmail.com`) · Password · Country: **France** → **Create**.
3. Create a second one for Family tests (`+nour2`).

### A8. Server notifications → RevenueCat (do it after C2, when you have the RevenueCat URL)
1. **Apps → Nour → App Information** (General) → section **App Store Server Notifications**.
2. **Production Server URL** → paste the URL from RevenueCat (C2) → Version **2**.
3. **Sandbox Server URL** → the same URL → Version **2** → **Save**.

### A9. Xcode capability
1. Open `nour_app/ios/Runner.xcworkspace` in Xcode.
2. Left panel: **Runner** project → target **Runner** → tab **Signing & Capabilities**.
3. **+ Capability** → double-click **In-App Purchase**. Do it for every configuration (Debug / Release / Profile) if Xcode shows them separately.

---

## B. Google Play Console (Android)

Site: <https://play.google.com/console> — owner or admin of the Nour app.

### B1. Payments profile
1. Play Console home → **Settings** (gear) → **Payments profile** → make sure a merchant profile exists and is verified. Without it, the *Monetize* menus are disabled.

### B2. Upload a build to internal testing (Play only sells products of an app that is on a track)
1. In `nour_app/`: bump the Android version code in `pubspec.yaml` above the live one, then:
   ```bash
   flutter build appbundle --release
   ```
   (`purchases_flutter` adds the `com.android.vending.BILLING` permission automatically.)
2. Console → **Nour** → **Test and release** → **Testing** → **Internal testing** → **Create new release**.
3. Upload `build/app/outputs/bundle/release/app-release.aab` → release name `2.1.0-premium-test` → **Next** → **Save and publish**.
4. Tab **Testers** → **Create email list** → add your test Gmail accounts → **Save** → copy the **opt-in link** and open it on each test phone with that account → **Accept**.

### B3. License testers (purchases are free and fast-renewing)
1. Console home (all apps) → **Settings** → **License testing**.
2. Add the same Gmail accounts → License response: **RESPOND_NORMALLY** → **Save changes**.

### B4. Subscription `nour_premium`
1. **Nour** → **Monetize with Play** → **Products** → **Subscriptions** → **Create subscription**.
2. Product ID: `nour_premium` · Name: `Nour Premium` → **Create**.
3. Fill **Benefits** (optional) and **Description** → **Save**.
4. **Add base plan**:
   - Base plan ID: `monthly`
   - Type: **Auto-renewing** · Billing period: **1 month**
   - Grace period: **3 days** · Account hold: on · Resubscribe: **Allow**
   - **Set prices** → France **9.99 €** → **Update other prices / Apply** → **Save** → **Activate**.
5. **Add base plan** again:
   - Base plan ID: `annual` · Auto-renewing · Billing period **1 year**
   - Grace period: **7 days** · Account hold: on
   - Price France **59.99 €** → **Save** → **Activate**.
6. Free trial offer on **each** base plan: open the base plan → **Add offer**:
   - Offer ID: `trial-7d`
   - Eligibility: **New customer acquisition** → **Never had this subscription**
   - **Add phase** → **Free trial** → duration **7 days**
   - **Save** → **Activate**.

### B5. Subscription `nour_family`
1. **Create subscription** → Product ID `nour_family` · Name `Nour Family` → **Create**.
2. **Add base plan**: ID `annual` · Auto-renewing · **1 year** · grace 7 days · France **89.99 €** → **Save** → **Activate**.
3. In that base plan → **Add offer**:
   - Offer ID: `launch-year1`
   - Eligibility: **New customer acquisition** → **Never had this subscription**
   - **Add phase** → **Single payment** → duration **1 year** → price France **69.99 €**
   - **Save** → **Activate**.

### B6. Service account for RevenueCat
1. <https://console.cloud.google.com> → select (or create) the Google Cloud project linked to Play.
2. **APIs & Services → Library** → enable **Google Play Android Developer API**, **Google Play Developer Reporting API**, **Cloud Pub/Sub API**.
3. **IAM & Admin → Service Accounts → + Create service account** → name `revenuecat` → **Create and continue** → roles: **Pub/Sub Editor** and **Monitoring Viewer** → **Done**.
4. Click the new account → tab **Keys** → **Add key → Create new key → JSON** → the file downloads (keep it safe, never in git).
5. Copy the account email (`revenuecat@<project>.iam.gserviceaccount.com`).
6. Back in Play Console (all apps view) → **Users and permissions** → **Invite new users** → paste that email.
   - **App permissions** → **Add app** → Nour.
   - Permissions: **View app information and download bulk reports**, **View financial data, orders and cancellation survey responses**, **Manage orders and subscriptions**.
   - **Invite user** → **Send invite**.
7. ⚠️ Google can take **up to 24–36 h** before these credentials work in RevenueCat ("credentials need attention" until then).

### B7. Real-time developer notifications (do it after C3)
1. In RevenueCat (C3) copy the generated **Pub/Sub topic**.
2. Play Console → **Nour** → **Monetize with Play** → **Monetization setup** → **Real-time developer notifications** → **Enable** → paste the topic → **Send test notification** → **Save**.

---

## C. RevenueCat

Site: <https://app.revenuecat.com>

### C1. Project
1. **+ Create new project** → name `Nour` → **Create**.

### C2. iOS app
1. Project → **Apps & providers** (Project settings → Apps) → **+ New** → **App Store**.
2. App name `Nour iOS` · **Bundle ID** `com.nourcommunity.nour`.
3. **In-App Purchase Key configuration**: upload the `.p8` from A6, enter **Key ID** and **Issuer ID**.
4. Optional: App Store Connect API key (A6 optional) to import products.
5. **Save changes**. On the same page copy **Apple Server to Server notification URL** → do **A8**.

### C3. Android app
1. **+ New** → **Play Store** → app name `Nour Android` · **Package name** `com.nourcommunity.nour`.
2. **Service account credentials JSON** → upload the file from B6 → **Save**.
3. **Google developer notifications** → **Connect to Google** → choose the Cloud project → RevenueCat creates a Pub/Sub topic → copy it → do **B7**.

### C4. Products
1. **Product catalog** → **Products** → **+ New** (or **Import** if the API keys are connected).
2. Create 6 products (app + identifier):
   - iOS: `nour_premium_monthly`, `nour_premium_annual`, `nour_family_annual`
   - Android: `nour_premium:monthly`, `nour_premium:annual`, `nour_family:annual` (Play format `subscriptionId:basePlanId`)

### C5. Entitlements
1. **Product catalog** → **Entitlements** → **+ New**:
   - Identifier `premium` · Description `Nour Premium` → **Add**.
   - Open it → **Attach** → select **all 6 products** → **Attach**.
2. **+ New** again:
   - Identifier `family_owner` · Description `Family Pack owner` → **Add**.
   - **Attach** → only `nour_family_annual` and `nour_family:annual`.

### C6. Offering
1. **Product catalog** → **Offerings** → **+ New** → identifier `default` · description `Default paywall` → **Add**.
2. In the offering → **+ New package** (three times):

| Package type / identifier | iOS product | Android product |
|---|---|---|
| **Annual** (`$rc_annual`) | `nour_premium_annual` | `nour_premium:annual` |
| **Monthly** (`$rc_monthly`) | `nour_premium_monthly` | `nour_premium:monthly` |
| **Custom** → identifier `family_annual` | `nour_family_annual` | `nour_family:annual` |

3. Offering → **Metadata** → **Edit** → paste and save:
   ```json
   { "highlight": "$rc_annual", "show_family": true }
   ```
   Optional: add a `copy` key to drive the paywall wording from RevenueCat (see *C6.1*).

### C6.1 Paywall wording (offering metadata `copy`)

Prices, trial length and intro offers always come from the stores. The `copy` key only changes **text**, so labels can be edited, or A/B tested with RevenueCat Experiments (one offering per variant), without an app release. Parsed by `PaywallCopyModel` (`features/premium/data/models/paywall_copy_model.dart`).

Rules:
- **Every key is optional.** Anything missing falls back to the ARB string in the app.
- **One entry per language**, keyed by the app locale (`en`, `fr`, `ar`, `de`, `nl`, `tr`, `id`, `ur`, `bn`, `ms`, `ru`). A language that isn't listed uses the ARB string, **not** English.
- **Benefits are all-or-nothing per language.** If one row lacks a language, the app shows its own ARB list for that language, so a card never mixes two languages.
- **Never put a price in a text.** Use placeholders. Their values come from the store, and if one has no value (for example `{percent}` when there is no monthly plan), the app uses its ARB string instead.

| Placeholder | Value |
|---|---|
| `{price}` | Store price + period, e.g. `$49.99/year` |
| `{intro_price}` | Intro (launch) price, only when the user is eligible |
| `{price_per_month}` | Store per-month price of the package |
| `{percent}` | Annual saving vs 12 × monthly |
| `{days}` | Free-trial length, only when the user is eligible |
| `{count}` | `members` of the package (default 5) |

Screen keys: `default` (onboarding, home banner, settings, deep link) and the contextual ones `dua_wall`, `reciter`, `family`, `widget`. Package keys are the RevenueCat **package identifiers**.

```json
{
  "highlight": "$rc_annual",
  "show_family": true,
  "copy": {
    "screens": {
      "default": {
        "title":    { "en": "Your practice, without limits.", "fr": "Votre pratique, sans limites." },
        "subtitle": { "en": "Unlock the complete Nour experience and deepen your deen every day.",
                      "fr": "Débloquez l'expérience Nour complète et approfondissez votre deen chaque jour." },
        "benefits": [
          { "title":    { "en": "Dua Wall", "fr": "Mur des douas" },
            "subtitle": { "en": "Ask and make duas with the community", "fr": "Demandez et faites des douas avec la communauté" } }
        ]
      }
    },
    "select_plan":       { "en": "Choose your plan", "fr": "Choisissez votre formule" },
    "select_plan_trial": { "en": "Select a plan for your free trial", "fr": "Choisissez une formule pour votre essai gratuit" },
    "cta":               { "en": "Continue", "fr": "Continuer" },
    "cta_trial":         { "en": "Start {days}-day free trial", "fr": "Commencer mon essai gratuit de {days} jours" },
    "trial_line":        { "en": "{days} days free, then {price}", "fr": "{days} jours gratuits, puis {price}" },
    "packages": {
      "$rc_annual":    { "name":  { "en": "Yearly", "fr": "Annuel" },
                         "badge": { "en": "Save {percent}%", "fr": "Économisez {percent} %" },
                         "note":  { "en": "Just {price_per_month}/month, billed yearly", "fr": "Seulement {price_per_month}/mois, facturé annuellement" } },
      "$rc_monthly":   { "name":  { "en": "Monthly", "fr": "Mensuel" } },
      "family_annual": { "name":  { "en": "Family", "fr": "Famille" },
                         "chip":  { "en": "{count} members", "fr": "{count} membres" },
                         "members": 5,
                         "note":  { "en": "{intro_price} first year, then {price}", "fr": "{intro_price} la première année, puis {price}" } }
    }
  }
}
```

These stay in the app on purpose, and the metadata can't change them: the auto-renewal legal text, "Cancel anytime", the trial reminder, and Restore / Terms / Privacy. They are store-review text and must stay exact in every language. `members` is display only: the server enforces the real family size (05).
4. Offerings list → `default` → **⋯** → **Make default** (it must show *Current*/*Default*).

### C7. Restore behaviour (decision O3)
**Project settings** → **General** → **Restore Behavior** → **Keep with original App User ID** → **Save**.

### C8. API keys
1. **Project settings** → **API keys**.
2. **Public app-specific keys**: copy the iOS key (`appl_…`) and the Android key (`goog_…`) → put them in `nour_app/.env`:
   ```
   REVENUECAT_APPLE_API_KEY=appl_xxxxxxxx
   REVENUECAT_GOOGLE_API_KEY=goog_xxxxxxxx
   ```
3. **Secret API keys** → **+ New secret API key** → name `supabase` → API version **V1** (our functions call `GET /v1/subscribers`; a V2-only key won't work) → **Generate** → copy the `sk_…` value **now** (shown once).
4. Store it in Supabase (from `backend/`):
   ```bash
   supabase secrets set REVENUECAT_SECRET_API_KEY=sk_xxxxxxxx
   ```

### C9. Webhook
1. If you don't have the webhook secret yet:
   ```bash
   openssl rand -hex 32
   ```
   ```bash
   supabase secrets set REVENUECAT_WEBHOOK_AUTH=<that value>
   ```
2. **Integrations** → **Webhooks** → **+ Add new webhook**:
   - Name: `Supabase`
   - Webhook URL: `https://<your-project-ref>.supabase.co/functions/v1/revenuecat-webhook`
   - Authorization header value: the **same** value as `REVENUECAT_WEBHOOK_AUTH` (raw, without "Bearer")
   - Environment: **Both production and sandbox**
   - Events / apps: **All**
   - **Save**.
3. **Send test event** → the delivery must show **200**. In Supabase → **Edge Functions → revenuecat-webhook → Logs** you'll see `TEST event`.
   - 401 → the header value and the secret differ.
   - 404 → the function isn't deployed or the project ref is wrong.

---

## D. Turn the features on (Supabase dashboard)

1. Supabase dashboard → your project → **SQL Editor** → **+ New query**.
2. Paste and **Run**:
   ```sql
   update public.app_config set value = 'true'
    where key in ('premium_enabled', 'family_enabled');
   select key, value from public.app_config order by key;
   ```
3. The app reads these flags at sign-in / app start: kill and reopen the app after changing them.

Rollback: set them back to `'false'`. Paying users keep access.

---

## E. Run the app on test devices

### iOS (real iPhone)
1. `nour_app/.env` has the RevenueCat keys (C8) and points to the Supabase project you prepared.
2. Install:
   ```bash
   cd nour_app && flutter pub get
   ```
   ```bash
   cd ios && LANG=en_US.UTF-8 pod install
   ```
3. Plug the iPhone, enable **Settings → Privacy & Security → Developer Mode**, then:
   ```bash
   flutter run --release
   ```
4. Sandbox account: on iOS 18+, **Settings → Developer → Sandbox Apple Account → Sign In** with the tester from A7 (older iOS: **Settings → App Store → Sandbox Account**). Do **not** sign the tester into the main Apple ID.
5. When you buy, the Apple sheet shows **[Environment: Sandbox]**. Nothing is charged.

### Android (real phone)
1. On the phone, the Play Store is signed in with a **license tester** account (B3) that accepted the internal-testing opt-in (B2).
2. Easiest reliable path: install the build **from the Play Store internal-testing link** (same signature as on Play).
3. For faster iterations with `flutter run`, the build must be signed with the **same release key** as the uploaded one (point the debug signing config to the release keystore), otherwise Play Billing may refuse.
4. The purchase dialog shows "Test card, always approves".

### Renewal speed in sandbox
| | Apple sandbox | Google license testers |
|---|---|---|
| 1 week | ~3 min | — |
| 1 month | ~5 min | ~5 min |
| 1 year | ~1 h | ~30 min |
| free trial | — | ~3 min |

---

## F. Test scenarios (where to tap)

### F1. Onboarding paywall (once in a lifetime)
1. Delete the app (or use a fresh device) → open → **Welcome** → **I am a worshipper** → go through onboarding.
2. After the last screen (name/gender) → **Continue** → the paywall appears over Home.
3. Tap **X** → you land on Home (+ the usual sign-in prompt if anonymous).
4. Reinstall → onboarding again with the same account → the paywall must **not** appear.
   Check: `select onboarding_paywall_shown_at from profiles where id = '<uid>';`

### F2. Purchase (trial) from the Home banner
1. Home → banner **Unlock Nour Premium** (under the week streak) → paywall.
2. **Yearly** is pre-selected → **Start my 7-day free trial**.
3. If the session is anonymous → the sign-in page opens first ("…to start your trial") → sign in with email/Apple/Google.
4. Store sheet → confirm with the sandbox/test account.
5. "Activating your Premium…" → **Welcome to Nour Premium** → **Alhamdulillah**.
6. Check in the SQL editor:
   ```sql
   select user_id, plan, period_type, premium_expires_at, environment, last_synced_at from subscriptions;
   select * from user_entitlements;
   select id, type, environment, processed_at, error from revenuecat_events order by received_at desc limit 10;
   ```
   Expected: `period_type = trial`, `environment = sandbox`, one `INITIAL_PURCHASE` event processed without error.

### F3. Subscription page, restore, expiry
1. Profile → **Subscription** (or Settings → Subscription): plan, "Free trial ends on …", **Manage subscription**, **Restore purchases**.
2. Delete & reinstall the app → sign in with the same account → Premium comes back without restoring.
3. Wait for sandbox expiry (cancel auto-renew in the store first) → the banner comes back, Premium reciters are locked again.

### F4. Premium reciters
1. With a **free** account: Settings → **Favorite reciter** → reciters with the **Premium** chip → tap one → teaser sheet → **Unlock my free trial** → paywall.
2. With an expired Premium whose favourite was Premium: open a surah → a one-time sheet says it plays with Alafasy instead.

### F5. Family Pack (two phones or two accounts: A owner, B member)
1. **A**: Profile → **Subscription** → **Upgrade to Family** (or paywall → **Family**) → buy → welcome **"Your family plan is active"** → **Share invite link**.
2. Invite sheet: code `XXX-XXX`, countdown, **Show QR code**, **Share invite link**, **Copy code**.
3. **B** (signed in, not anonymous): Settings → **Join a family with a code** → type the code (or **Scan a QR code**) → preview "A invites you to join" → **Join the plan** → "Welcome to A's family" → **Open my family**.
4. Both: Profile → **My family** → seats 2/5, member cards, **Top 5** (Week / Month / All time), goals.
5. **B** does a dhikr → **A** pulls to refresh → B's dhikr chip is on, ajr increases.
6. **A** → **New goal** → *Family dhikr* → contributions from both phones → push at 25 / 50 / 75 / 100 %.
7. **A** → member card **⋯** → **Remove** → B loses Premium immediately (B: Settings → Subscription shows Free).
8. Notifications check:
   ```sql
   select id, kind, template, status, attempts, last_error from push_outbox order by id desc limit 10;
   ```
   `sent` = OK · `pending` stuck = cron/Vault not set · `failed` with `send_push_401` = internal key mismatch.

### F6. Kill switch
1. SQL: set `premium_enabled` to `'false'` → reopen the app → no banner, no Subscription row for free users, all reciters free; a Premium account still has its features.

> `https://nour-community.com/f/CODE` links only work once `docs/v2_premium/web/*` is deployed on the website. Until then test with typed or scanned codes.
