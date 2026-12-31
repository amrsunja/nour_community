# Nour: GDPR and legal gap analysis (site + app)

Prepared 22 December 2026 from three sources:
- the live pages https://nour-community.com/privacy-policy and /terms-of-use ("juin 2026, v1.0");
- the home page's HTML and network requests;
- the code in this repo (migrations, edge functions, `nour_app/`).

> This is a technical and legal checklist, not legal advice. A French lawyer who knows GDPR and consumer law (*avocat RGPD / droit de la consommation*) should review the final texts before you publish them, mainly the mosque terms, the donation flows and the non-EU country annex.

The prompt to give the website's Claude Code is in [02_SITE_PROMPT.md](02_SITE_PROMPT.md).

---

## 1. The five biggest risks

| # | Risk | Why it matters | Fix |
|---|---|---|---|
| 1 | **The privacy policy describes a different app.** It says: no precise geolocation, "anonymised" device ID, only Stripe and Supabase as recipients, everything stored in the EU. | The app uses GPS (prayer times, Qibla, mosque search) and Firebase Analytics, Crashlytics and FCM (Google). It also uses RevenueCat, Apple and Google, Resend and OpenStreetMap, and the Supabase region is not confirmed. An inaccurate policy breaches GDPR art. 12–14 and is a misleading commercial practice (L121-2 C. conso). | Rewrite it from the real inventory (site prompt). |
| 2 | **Religious data with no art. 9 basis.** | Everything an Islamic app logs about practice reveals religious belief: dhikr and adhkar logs, Quran progress, practice level, mosque followed or joined, zakat and sadaqa, Dua Wall posts, plus analytics events such as `dhikr_phrase`, `prayer`, `surah`. The CJEU reads this broadly (C-184/20, 2022). A company (SAS) can only rely on **explicit consent** (art. 9(2)(a)). | **App:** add an explicit consent screen in onboarding. **Site:** policy explains it. Run a **DPIA** (art. 35) and appoint a **DPO**: large-scale processing of special-category data is the company's core activity (art. 37(1)(c)). |
| 3 | **Firebase Analytics is on with no consent**, and it is tied to the Supabase uid. | Reading or writing on the device for analytics needs prior consent (art. 82 Loi I&L, ePrivacy). Firebase does not meet the CNIL's audience-measurement exemption. | **App:** analytics off by default, consent toggle in onboarding and settings, call `setAnalyticsCollectionEnabled` only after opt-in. Crashlytics can stay on under legitimate interest, with an opt-out. |
| 4 | **Mosques see personal data and nothing governs it.** Admins see name, email, phone, birth date, volunteer flag and donors' emails, and can export CSV. Mosques also upload data about third parties (imams, *janaza* notices). | With no contract, Nour is exposed for anything a mosque does with an export. GDPR art. 26 / 28 needs a defined role split. | New **Conditions Partenaires Mosquées** + **DPA** (art. 28 annex). Accepting them is required in mosque onboarding. |
| 5 | **Money flows don't match the terms.** The CGU says donations go through "Nour Charity (loi 1901), a separate entity". In the code, zakat and impact donations are collected on **Nour's own Stripe account** and paid out by hand. One "donation" project funds the app itself ("Help us build the Nour app"). The site says Premium is 4,99 €/month; the app sells 9,99 €/month, 59,99 €/year, Family 89,99 €/year (69,99 € the first year), each with a 7-day trial. The home page says "100% Donations redistributed", but Stripe fees are deducted unless the donor covers them. | Collecting funds for third parties without a payment licence or agent status may break the payment services rules (DSP2 / CMF). A "donation" to a company is not deductible, and Apple guideline 3.2.1(vi) only allows donations to approved non-profits. The wrong price and the "100%" claim are misleading practices. | Decide **who legally receives** impact and zakat donations (see open questions). Turn the "app" project into a *soutien* or a purchase, or remove it. Fix the prices and the "100%" wording. |

---

## 2. What the current site texts get wrong or leave out

### Legal notice (*mentions légales*), required by the LCEN
Missing: legal form and share capital, RCS Paris number, the full 14-digit SIRET (the site shows 9 digits, `104 843 024`, which is a SIREN), intra-EU VAT number, director of publication, and the host (**Netlify, Inc.**, 512 2nd Street, Suite 200, San Francisco, CA 94107, USA; confirm the address). The CGU is titled "CGU et mentions légales" but has none of this.

### Privacy policy

**Missing:**
- legal bases for each purpose;
- art. 9 explicit consent;
- a retention period for each data type;
- a full list of processors, with countries and transfer safeguards (EU-US Data Privacy Framework / SCCs);
- these rights: restriction, withdrawal of consent, instructions on what happens to data after death (*directives post-mortem*, art. 85 Loi I&L, a French-only requirement);
- DPO contact;
- anonymous accounts (the default sign-in);
- what other people can see: family members see name, avatar, streak, ajr and today's activity; mosques see members and donors; the Dua Wall is public (anonymous to other users, but known to Nour); avatars sit in a **public** storage bucket;
- device permissions: location (including *background* location declared on Android), camera, notifications;
- push notifications and mosque broadcasts;
- moderation (a post is hidden automatically after 2 reports);
- Quran text and audio calls to third-party CDNs (they see the IP address);
- the deletion process, including the fact that a store subscription is not cancelled by deleting the account;
- the absence of an export feature (portability must be done by email until one exists).

**Age is inconsistent:** the privacy policy says 13+, the CGU says 13+ with parental consent from 13 to 18. France sets **15** as the age of consent for these services (art. 45 Loi I&L). Under 15, the parent and the child must both consent. Germany, the Netherlands and Ireland use 16, Spain and Italy 14, Belgium and the UK 13.

### Terms of use (CGU)

**Clauses void or unenforceable against consumers:**
- "Modifiable à tout moment": changes need advance notice and the right to cancel (R212-1 C. conso).
- The 12-month liability cap and the exclusion of indirect loss: limiting a consumer's right to compensation is on the black list of unfair clauses (R212-1 6°). Keep the cap only in the mosque (B2B) terms.
- "Courts of the registered office": a consumer can always sue in their own country's courts (Brussels I bis art. 18). Choosing French law cannot remove the mandatory protections of the consumer's country (Rome I art. 6).

**Outdated:** the EU ODR platform link (ec.europa.eu/consumers/odr). The platform was closed on 20 July 2025 (Reg. (EU) 2024/3228).

**Missing:**
- **consumer mediator**, which is mandatory (L612-1 C. conso): name, website and how to contact them;
- legal guarantee of conformity for digital content and services (L224-25-1 and following);
- subscription and trial terms;
- the 14-day withdrawal right and how digital content is excluded from it (L221-28 13°): it applies when purchases go through the App Store or Google Play, and those stores handle refunds;
- **DSA** rules for user content: a single point of contact (art. 11–12), a description of moderation in the terms (art. 14), notice and action (art. 16), a statement of reasons (art. 17), reporting suspected offences (art. 18);
- account suspension;
- the anonymous-account mode;
- the Family Pack rules;
- the Ajr and energy points: they have no cash value and cannot be transferred.

**Questionable:** "Les contenus sont validés par des savants qualifiés". If you can't prove it for every piece of content, it is a misleading claim. Either name the scholars and the review process, or soften the wording.

### Missing pages
- *Mentions légales*
- Subscription terms (*Conditions d'abonnement*): CGV for Premium and Family
- Donation terms (*Conditions des dons*): Nour impact projects vs mosques
- **Conditions Partenaires Mosquées** + **DPA**
- Community guidelines and how to report content (DSA)
- **Account deletion page on the web.** Google Play requires one, and Apple expects it too.
- List of processors (*sous-traitants*)
- Version history of the texts

### Website technical issues
- **Google Fonts is loaded from `fonts.googleapis.com`**, which sends visitors' IP addresses to Google without consent (German case law, LG München 2022). Host the fonts on the site, and GSAP too (served from `cdn.jsdelivr.net`). After that, the site really does use only a strictly necessary `localStorage` entry (`nour_lang`), so **no cookie banner is needed**.
- Console error on the legal pages: `Cannot read properties of null (reading 'style') at lerp`.
- The legal pages still say "Get early access" while the home page says "Download".
- The legal links are only in the navigation menu: add a footer on every page.

---

## 3. App changes (the site texts can't fix these)

Put them on `feat/...` branches in this repo. The site texts should describe the app **after** these fixes, so release the app and the site together.

| Priority | Change | Where |
|---|---|---|
| P0 | Explicit consent screen (art. 9) in onboarding: "Nour processes data on my religious practice…", with a link to the policy. Store `consented_at` and the version on the server. Accepting the CGU and privacy policy is a checkbox + link screen, versioned. | onboarding, new migration |
| P0 | Firebase Analytics **off by default**, switched on after opt-in. Toggle in Settings. Don't send `dhikr_phrase` / `surah` / `prayer` as event parameters, or only with consent. Set Firebase retention to 14 months. | `main.dart:88`, `analytics_repo.dart` |
| P0 | Fix `delete_account()` for donors: `transactions.user_id` and `donation_subscriptions.user_id` (and `payouts.created_by`) are `on delete restrict`, so deletion fails. Pseudonymise instead (`user_id → null` + keep the accounting record 10 years, L123-22 C. com). | **Done:** `20261231000100_donor_account_deletion.sql` |
| P0 | `mosque_receipts.user_id` is `on delete cascade`, so issued tax receipts disappear when the donor deletes their account. The mosque must keep them for 6 years (L102 B LPF). Switch to `set null` + a donor snapshot. | **Done:** `20261231000100_donor_account_deletion.sql` |
| P0 | Age check: date of birth or "I am 15 or older" at sign-up. Under 15: parental consent, or no account. | onboarding |
| P1 | Erasure at processors on deletion: RevenueCat `DELETE /subscribers` and Stripe `customers.del` (keep the invoices). | `delete_account` + edge function |
| P1 | Request background location only if a feature needs it. Otherwise remove `ACCESS_BACKGROUND_LOCATION` and "Always" from iOS. | Android manifest, `Info.plist` |
| P1 | Notice at the moment data is shared: "Your name and email will be visible to [Mosque]" when joining a mosque, donating to one (unless anonymous) or applying as a volunteer. | mosques |
| P1 | The mosque onboarding requires accepting the mosque terms and the DPA (versioned, timestamped). | mosque_onboarding |
| P1 | Data export (portability, art. 20): a JSON export from Profile. | new RPC |
| P2 | `email_exists` can be called by `anon`, which lets anyone check whether an email has an account. Rate-limit it or rework the flow. | migration |
| P2 | `payout-proofs` bucket readable by every signed-in user: check it holds no personal data. | storage policy |
| P2 | Delete inactive anonymous accounts after 24 months. | cron |
| P2 | Add `PrivacyInfo.xcprivacy`. Make the Apple privacy labels and the Google Play Data safety form match the new policy. | iOS / stores |

---

## 4. Rules by country

**Tier 1: required now** (French company, EU users):
- GDPR and the Loi Informatique et Libertés;
- CNIL;
- Code de la consommation;
- LCEN;
- DSA;
- the French "séparatisme" law (loi 2021-1109) for associations that are mosques;
- tax rules for receipts: CGI art. 200, 238 bis, 1740 A, 222 bis.

**Tier 2: needed because the app is localised and sold in these markets:**

| Market (language) | Key rules | What to add |
|---|---|---|
| UK (en, GBP) | UK GDPR, DPA 2018, Data (Use and Access) Act 2025, ICO **Children's Code** | **UK representative (art. 27)**, ICO complaint route, child-friendly defaults |
| Germany, Netherlands, Belgium (de, nl) | GDPR + TDDDG §25 (DE); consent age 16 (DE, NL), 13 (BE) | Table of ages by country |
| Turkey (tr) | KVKK 6698: religion is a special category; cross-border transfer rules reformed in 2024 | Turkish *aydınlatma metni* (privacy notice), explicit consent, **VERBIS** registration (check whether a foreign controller must register) |
| Indonesia (id) | UU PDP 27/2022 (in force October 2024, applies from abroad) | Indonesian annex, rights, children's data |
| Malaysia (ms) | PDPA 2010 as amended in 2024 (DPO, breach notification, portability) | Notice in **Malay and English** |
| Saudi Arabia, UAE, Morocco, Egypt (ar) | Saudi PDPL (religious belief is sensitive), UAE PDPL, Morocco law 09-08 (CNDP), Egypt law 151/2020 | Arabic annex; Saudi Arabia may need a local representative |
| Russia (ru) | 152-FZ: **personal data of Russian citizens must be stored on servers in Russia**, and the regulator must be notified | **Business decision:** either don't offer the app in Russia (stores) or get local counsel. Hosting in the EU breaks this rule. |
| Pakistan (ur), Bangladesh (bn) | No settled comprehensive law (Pakistan has a draft bill; Bangladesh has a 2025 ordinance, status to check) | Keep the EU standard; check with counsel |
| USA / Canada | COPPA (under 13), CAN-SPAM; Quebec Law 25 (privacy officer, French) | Under-13 exclusion clause |

Recommended approach: **one GDPR-level policy for everyone** (the strictest standard), plus a short **"Additional information by country"** annex for UK, TR, ID, MY, SA/AE/MA, RU, US/CA.

---

## 5. Questions only you can answer (the site prompt has a placeholder for each)

1. Full 14-digit SIRET, RCS, share capital, VAT number, director of publication.
2. **Who owns the Stripe account that collects zakat and impact-project donations: Nour Community SAS or Nour Charity?** If it is the SAS, a lawyer must look at it before publishing (payment agent status, or moving to Stripe Connect for Nour Charity).
3. Nour Charity: RNA, address, is it recognised as being of general interest (*intérêt général*, which allows tax receipts), and who controls the donor data?
4. Supabase project region (check in the dashboard → Settings → General). RevenueCat, Resend and Firebase regions.
5. DPO: internal or external? Contact address (for example `dpo@nour-community.com`) and a reporting address (`signalement@…`).
6. Consumer mediator chosen (for example CM2C, Médicys, MEDIATION-NET): you must sign up with one before naming it.
7. Do you want to keep the Russian market?
8. Minimum age: 15 everywhere (simplest), or a table by country?
