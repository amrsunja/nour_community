# Prompt for the website's Claude Code (nour-community.com)

Paste everything below the line into Claude Code, opened in the **website** repository.

---

You are working on the nour-community.com website for **Nour Community SAS** (Paris, France). The company publishes the Islamic app "Nour" (iOS `id6777538917`, Android `com.nourcommunity.nour`).

The goal: bring the site's legal texts in line with the GDPR, the French and EU rules that protect consumers, and what the app actually does. That includes how the app works with **partner mosques**.

The site today:
- static HTML, hosted on Netlify;
- GSAP loaded from jsDelivr, Google Fonts loaded from Google;
- client-side translation into 11 languages, with the choice saved in `localStorage.nour_lang`;
- pages `/`, `/about`, `/privacy-policy`, `/terms-of-use`.

## 0. Before writing anything

1. Explore the repo. Work out how pages are built, how translations are stored and switched (keys / JSON / inline objects), and how deployment works (`netlify.toml`, redirects).
2. Read the current `/privacy-policy` and `/terms-of-use` texts in full, in every language.
3. Show me a short plan (files to create or change, how translations will be organised), then start. Work on a `feat/legal-rgpd-update` branch. **Don't deploy and don't push to `main`.**

## 1. Rules for writing

- **French is the reference version.** Write every text in French first, then translate it into all 11 site languages: fr, en, de, nl, tr, id, ms, ru, ar, ur, bn. Check right-to-left display for **ar and ur** (`dir="rtl"`, tables of contents, lists, tables). Add to each page: "En cas de divergence, la version française prévaut, sans préjudice de l'interprétation la plus favorable au consommateur".
- **Never invent a fact about the company.** Put every unknown fact in this exact form: `[[À COMPLÉTER : description]]`. Add a script `scripts/check-legal-placeholders.sh` that lists the placeholders left and fails if any remain. Write `LEGAL_TODO.md` with the full list.
- Plain, readable language (GDPR art. 12): short sentences, tables for bases, retention and processors, a summary at the top of each page.
- Every page shows: version number, effective date, link to the previous versions. Start the new texts at **v2.0**. Keep v1.0 archived at `/legal/archive/…`.
- Don't add any tracker, analytics or third-party script.

## 2. Facts to use (from the app's code, December 2026)

**Company:** Nour Community SAS, 50 avenue des Champs-Élysées, 75008 Paris. Number shown today: "104 843 024" (9 digits, which is a SIREN, not a SIRET). Contact: contact@nour-community.com.

Unknown, so use placeholders: full SIRET, RCS Paris, share capital, intra-EU VAT number, director of publication, DPO, reporting email, consumer mediator.

**Site host:** Netlify, Inc., 512 2nd Street, Suite 200, San Francisco, CA 94107, USA. `[[À COMPLÉTER : vérifier l'adresse et le téléphone de Netlify]]`.

**User features:**
- dhikr counter, adhkar with reminders, duas, daily ayah;
- Quran (text from api.alquran.cloud, tafsir from jsDelivr, recitation audio from a third-party CDN);
- 40 Nawawi hadith;
- daily quiz and the "Quiz History" game (energy, levels);
- tools: prayer times, Hijri calendar, Qibla, zakat calculator;
- Ajr points and a streak: no cash value, cannot be redeemed;
- statistics and favourites;
- "Impact": charity projects, donations and zakat;
- mosque search on a map (OpenStreetMap); follow, choose a main mosque, join as a member (optionally paying a membership fee), donate, attend events, apply as a volunteer (free-text message), say a dua on a post, mosque tax receipts;
- **Dua Wall**: a public wall of duas (Premium to post, one per day, optionally anonymous to other users), "Ameen", reporting. A post is hidden automatically after 2 reports and then reviewed by an admin;
- local reminders and push notifications;
- Premium;
- Family Pack (up to 5 people, join by code or QR).

**Accounts:**
- anonymous by default on first launch;
- then link an email (code by email), Google or Apple;
- deletion in the app under Profile → Delete account. Deleting the account **does not cancel** an App Store or Google Play subscription.

**Personal data:**
- Profile: first name, avatar (photo stored in a **public** storage area: anyone with the link can see it), gender (optional), practice level ("Débutant / En progression / Établi / De retour"), daily practice time, country, time zone, language, notification preferences.
- **Religious practice (special-category data, GDPR art. 9):** dhikr, adhkar, duas, ayah and hadith logs; Quran progress; ajr log and daily activity; quizzes and answers; favourites; mosques followed or chosen; membership; mosque posts viewed; events attended; duas said on posts; Dua Wall posts and "Ameen"; zakat and sadaqa.
- Location: GPS is used **on the device** for prayer times, Qibla and mosque search. Coordinates are sent to the server only for a mosque search and **are not stored there**. Reverse geocoding goes through the phone's system (Apple / Google). `[[À COMPLÉTER : confirmer si la localisation en arrière-plan est utilisée ; sinon ne pas la mentionner]]`
- Device: push token (FCM), platform, app version, language, time zone, last activity; notification log; analytics events and screen views (Firebase Analytics, linked to the account ID); crash reports (Crashlytics).
- Mosque membership (form filled in by the user): first name, last name, **date of birth**, profession, email, phone, volunteer, date of consent.
- Donations and payments: amounts, type (zakat / donation / mosque sadaqa / campaign / membership fee), anonymous option, Stripe IDs, recurring donations, refunds; for tax receipts: full name, address, postal code, city, country; receipt PDFs.
- Subscriptions: product, store, trial, renewal, billing issues, refunds (receipts are checked by RevenueCat; Nour never sees card numbers).
- Family: group, members, invitations, shared goals and contributions. **Members see each other's** first name, avatar, streak, ajr totals, activity for the day, and a top 5.
- Dua Wall reports: reason and details; moderation log.

**Who sees what:**
- **Other users:** Dua Wall posts (author hidden if anonymous), avatar, first name.
- **Family members:** see the list above.
- **The mosque**, for a user who follows it or is a member: first name, avatar, since when; and for members, also email, phone, volunteer, date of birth. Donors to the mosque: first name, avatar, email (unless the gift is anonymous). Volunteer applications with their message. The mosque can **export these lists as CSV**.

**Processors and recipients**

| Recipient | Role | Country |
|---|---|---|
| Supabase (database, authentication, storage, functions) | processor | `[[À COMPLÉTER : région du projet Supabase]]` |
| Google Firebase (Analytics, Crashlytics, Cloud Messaging) | processor | USA / EU, Data Privacy Framework + SCCs |
| RevenueCat (subscription management) | processor | USA, DPF / SCCs |
| Apple (App Store, Sign in with Apple) and Google (Google Play, Google Sign-In) | independent controllers | |
| Stripe (payments, Apple Pay / Google Pay; Stripe Connect for mosques) | controller and/or processor depending on the flow | Ireland / USA |
| Resend (transactional email) | processor | `[[À COMPLÉTER]]` |
| OpenStreetMap (map tiles) and the Quran text and audio CDNs | receive the IP address | |
| Netlify (site host) | processor | USA |

**Subscriptions** (via App Store / Google Play, managed by RevenueCat):
- Premium: 9,99 €/month or 59,99 €/year, 7-day free trial;
- Family: 89,99 €/year (launch offer 69,99 € the first year);
- prices vary by country and store; the price shown in the store when you buy is the one that applies.

Premium unlocks: posting on the Dua Wall, premium reciters, the Family hub, the Quiz History levels beyond the free ones. Renewal is automatic. Cancel and get refunds through the store. **Fix the wrong price "4,99 €/mois" in the current CGU.**

**Donations, two distinct flows:**
1. **Mosques:** sadaqa (one-off, monthly or yearly), campaigns, membership fees. Paid through **Stripe Connect, directly to the mosque's Stripe account**: the mosque is the beneficiary and the merchant of record, and Nour charges no commission today. Before donations open, the mosque must pass a Benevity verification approved by Nour. Tax receipts (France only, Cerfa 11580) are **issued by the mosque under its responsibility**, after a sworn statement.
2. **Nour impact projects and zakat:**
   - `[[À COMPLÉTER : entité juridique qui encaisse — Nour Community SAS ou l'association Nour Charity (RNA, adresse, statut d'intérêt général)]]`;
   - payouts to partner organisations are made by hand, with public proof of transfer;
   - the donor can choose to cover the Stripe fees;
   - recurring donations are possible.

   ⚠️ Don't promise "100% reversé" unless fees are covered or paid by Nour. Write the actual rule.

## 3. Pages to create or rewrite

Add a **footer on every page** with links to all the legal pages. Use these paths and keep 301 redirects from the old ones:

| Page | Path |
|---|---|
| Legal notice (*mentions légales*) | `/legal-notice` |
| Privacy policy | `/privacy-policy` (rewrite) |
| Terms of use (CGU) | `/terms-of-use` (rewrite) |
| Subscription terms (*Conditions d'abonnement*, CGV) | `/subscription-terms` |
| Donation terms | `/donation-terms` |
| Mosque partner terms | `/mosque-terms` |
| Data processing agreement for mosques (DPA) | `/mosque-dpa` |
| Community guidelines and reporting | `/community-guidelines` |
| Account deletion | `/delete-account` |
| List of processors | `/subprocessors` |
| Version history | `/legal/archive` |

### 3.1 Legal notice (LCEN)
Publisher (company name, SAS, share capital, address, RCS, SIRET, VAT, email, phone), director of publication, host (Netlify), intellectual property, credits (fonts, Quran sources, icons).

### 3.2 Privacy policy (GDPR art. 12–14, Loi Informatique et Libertés)
Required sections:

1. Summary in 5 points.
2. Controller + DPO contact.
3. **Roles:**
   - Nour is the controller for accounts and the app.
   - **Each mosque is an independent controller** for its members, donors and followers (from the moment it can see their data).
   - Nour acts as the mosque's **processor** for the member, donation and receipt management tools.
   - Apple, Google and Stripe are independent controllers for their part.
4. **Data by feature** (a table per feature: data, source, required or optional).
5. **Purposes → legal basis** table:
   - service delivery: the contract;
   - religious-practice data: **explicit consent, art. 9(2)(a)**, which can be withdrawn at any time;
   - analytics: consent;
   - crash reports and security: legitimate interest, with an opt-out;
   - payments and accounting: legal obligation and the contract;
   - push notifications: consent given through the system prompt;
   - moderation: legitimate interest and legal obligation (DSA);
   - sharing with the mosque: the user's action (joining, donating) + information given in the app.
6. Anonymous accounts.
7. Location, camera, notifications (permissions can be withdrawn in system settings).
8. What other people can see (family, mosques, public Dua Wall, avatar stored in a public area).
9. Recipients and processors (table + link to `/subprocessors`) and **transfers outside the EU** (DPF, SCCs).
10. **Retention** table. Use these periods unless I tell you otherwise:
    - active account: kept until deletion, then erased within 30 days;
    - inactive anonymous account: 24 months;
    - accounting and payment records: 10 years, **pseudonymised** after the account is deleted (Code de commerce L123-22);
    - tax receipts: kept by the mosque for 6 years (LPF L102 B);
    - analytics: 14 months;
    - crash reports: 90 days;
    - push log: 30 days;
    - subscription events: 400 days;
    - reports and moderation: 1 year after the decision;
    - support emails: 3 years.
11. **Rights:** access, rectification, erasure, restriction, objection, portability, withdrawal of consent, not being subject to a decision based solely on automated processing (say there is none: the automatic hiding after 2 reports is reviewed by a person), **instructions on what happens to data after death** (art. 85 Loi I&L), complaint to the CNIL. How to exercise them, the 1-month response time, ID checks only if there is reasonable doubt.
12. **Minors:**
    - Minimum age **15** in France without parental consent (art. 45 Loi I&L).
    - Elsewhere, the age set by local law: table DE / NL / IE 16, ES / IT 14, BE / UK 13. `[[À COMPLÉTER : âge minimum retenu]]`
    - Under that age, parental consent is required.
    - No accounts for under-13s.
13. Security (encryption, row-level access control, access restricted to admins).
14. Cookies and similar technology on the **site**: only `nour_lang` (language, strictly necessary), no tracking, no banner needed. On the **app**: analytics off until you consent.
15. **Additional information by country:** UK (UK GDPR, representative `[[À COMPLÉTER]]`, ICO); Switzerland (revFADP, FDPIC); Turkey (KVKK, privacy notice); Indonesia (UU PDP 27/2022); Malaysia (PDPA, notice in Malay and English); Saudi Arabia (PDPL); UAE (PDPL); Morocco (law 09-08, CNDP); Russia (152-FZ, `[[À COMPLÉTER : décision de service]]`); USA (COPPA); Canada / Quebec (Law 25).
16. Changes to the policy: 30 days' notice in the app or by email for significant changes.

### 3.3 Terms of use (CGU)
Remove or rewrite every clause that is void against consumers:
- unlimited "modifiable à tout moment": replace with notice + the right to cancel;
- 12-month liability cap and exclusion of indirect loss: remove for consumers;
- the courts clause: keep French law, **without depriving the consumer of the mandatory protections of their country**, and **let them sue in their own country's courts**;
- the ODR link: remove, the EU platform closed on 20 July 2025.

Required content:
- Service and access: anonymous account, linked account, minimum age.
- Religious content: informational and spiritual only, not a *fatwa*. Replace "validés par des savants qualifiés" with `[[À COMPLÉTER : processus de revue réel / noms]]` or a careful wording.
- Ajr points and Quiz energy: no cash value, cannot be transferred, can change.
- Family Pack: who manages it, what members see of each other, the organiser's responsibility for invited minors.
- User content (Dua Wall): licence granted to Nour to display it, prohibited content (hate, apostasy accusations / *takfir*, harassment, personal data about others, spam, fundraising), moderation, sanctions, appeals. Link to `/community-guidelines`.
- Suspension and termination (gradual and with reasons given, DSA art. 17).
- Intellectual property; third-party sources (Quran text and audio, translations).
- Availability, legal guarantee of conformity for digital content (L224-25-1 and following C. conso).
- Personal data: link to the policy.
- Mandatory **consumer mediator** (L612-1): `[[À COMPLÉTER : nom, site, adresse du médiateur]]`.

### 3.4 Subscription terms (CGV): Premium and Family
- Pre-contract information (L111-1): features, price including VAT, length, automatic renewal, 7-day trial that turns into a paid plan unless cancelled at least 24 hours before it ends, family launch offer.
- Purchases through Apple / Google: the store bills you (as merchant of record) and handles **cancellation and refunds**. Add links to each store's subscription management page.
- **14-day withdrawal right** (L221-18) and how it applies to digital content and services that start straight away (L221-28 13°, L221-25), as the stores apply it.
- Information before each renewal of yearly plans (L215-1).
- Deleting the account ≠ cancelling the subscription.
- Upgrading from Premium to Family is prorated by the store.
- If an entitlement is withdrawn (refund, fraud), Premium access stops.
- Price changes: notice and the right to cancel.

### 3.5 Donation terms
Split them clearly:
- **(A) Donations to a mosque:**
  - the contract is between the donor and the mosque;
  - Nour is a technical intermediary and **never holds the funds**;
  - Stripe handles the payment on the mosque's account;
  - receipts are issued by the mosque under its sole responsibility;
  - refunds are requested from the mosque;
  - recurring donations can be cancelled in the app.
- **(B) Nour impact projects and zakat:**
  - who receives the funds `[[À COMPLÉTER]]`;
  - Nour's role as an **agent (*wakil*)** for zakat, with the timeline and how funds are passed on;
  - the fee rule;
  - proof of payment published;
  - whether a tax receipt is available `[[À COMPLÉTER]]`;
  - what happens to funds if a project is cancelled;
  - refunds.
- A gift to a company (SAS) is not a tax-deductible donation: if a project funds the app, name it "soutien", not "don".

### 3.6 Mosque partner terms (B2B contract, accepted during mosque onboarding)
This page protects Nour. Write it as a contract between professionals; the B2B liability cap is allowed here.

1. **Parties and eligibility:**
   - an association under the 1901 or 1905 laws, or the foreign equivalent, properly registered;
   - the person signing has the authority to commit it;
   - the information given (RNA, SIREN, address, signatory) is accurate and kept up to date.
2. **Verification and suspension:** Nour may ask for documents, refuse, suspend or close an account (inaccurate information, risk, a complaint, a request from an authority, a breach of these terms). Suspension can be immediate where there is a serious risk.
3. **Service:** mosque page, prayer and iqama times, posts (announcements, events, volunteering, janaza), push notifications (limited to 2 per week), management of members, followers and donors, CSV export, campaigns, receipts. No guaranteed results or availability.
4. **Content published by the mosque:**
   - the mosque is solely responsible for it, as publisher;
   - it guarantees it holds the rights to photos and texts;
   - it guarantees it has the **consent** of the imams pictured and of the families for *janaza* notices;
   - no content that is illegal, hateful, calls for violence or discrimination, or is political or electoral;
   - Nour applies the DSA: it can remove content and give the reasons.
5. **Donations and money:**
   - Stripe Connect: the mosque accepts Stripe's Connected Account Agreement and is the beneficiary and merchant of record;
   - Nour does not hold funds and charges 0% commission today (any future commission with 30 days' notice);
   - the mosque handles refunds and disputes;
   - **compliance:**
     - anti-money-laundering and terrorist-financing rules (LCB-FT);
     - not appearing on EU or French **asset-freeze lists** (national register of frozen assets) or UN lists;
     - accurate use of funds as announced;
     - for French religious associations: the obligations of the loi 2021-1109 (declaring foreign resources, annual accounts);
   - Nour may freeze donations on the platform side if a risk is reported.
6. **Tax receipts:**
   - issued under the **mosque's sole responsibility**, after its sworn statement that it is eligible (CGI art. 200 / 238 bis);
   - the mosque bears the **tax penalty** (art. 1740 A CGI) and the annual declaration (art. 222 bis CGI);
   - the mosque keeps them for 6 years.
7. **Personal data:**
   - the mosque is an independent controller for its member register, its follower and donor lists and their exports;
   - its legal basis for members can be art. 9(2)(d) (a non-profit body with a religious aim, processing for its members, no disclosure to third parties without consent);
   - Nour is its **processor** for the hosting and management tools → **DPA** (`/mosque-dpa`);
   - the mosque: uses exports only for its own purposes, **never** for advertising or resale, keeps them secure, deletes them when no longer needed, answers requests from data subjects, reports any data breach to Nour within 24 hours;
   - Nour does not let the mosque see users' religious-practice data (logs, quizzes and so on), only what is listed in the policy.
8. **Indemnity:** the mosque holds Nour harmless from any claim, fine or cost caused by its content, its donations, its receipts or its use of data.
9. **Liability:** Nour's total liability is capped at the amounts the mosque paid Nour in the past 12 months (0 € today → set a fixed minimum `[[À COMPLÉTER]]`); indirect loss is excluded; nothing here limits liability for wilful misconduct or gross negligence.
10. **Intellectual property and licences:** licence granted to Nour to display the mosque's logo and content; licence to the Nour brand limited to promoting the partnership.
11. **Length, termination:** at any time by the mosque; data returned or deleted within 30 days (subject to legal retention).
12. Changes to the terms (30 days' notice), French law, **Paris courts** (B2B), French version prevails.

### 3.7 DPA for mosques (GDPR art. 28)
Subject and length; nature and purposes; data types (members: last name, first name, date of birth, profession, email, phone, volunteer; donors; followers); data subjects; obligations of the processor (Nour):
- acts only on documented instructions;
- confidentiality;
- security measures (annex);
- sub-processors (link to `/subprocessors`, notice of changes, the right to object);
- helping the mosque answer data subjects' rights;
- breach notification **within 48 hours**;
- deletion or return at the end;
- audits (documentation first, on-site at most once a year, with notice);
- transfers.

Annexes: description of the processing, technical and organisational measures (TOMs), sub-processors.

### 3.8 Community guidelines and reporting (DSA)
- Single point of contact for authorities and users (art. 11–12) `[[À COMPLÉTER : email]]`.
- How moderation works: reports in the app, automatic hiding after 2 reports, review by a person.
- Notice form for illegal content (art. 16): web form or an email with the required fields:
  - content URL or ID;
  - reasons;
  - name and email of the person reporting;
  - statement of good faith.
- Statement of reasons for decisions (art. 17), internal appeal, out-of-court dispute settlement.
- Reporting suspected crimes to the authorities (art. 18).
- Note to the team: Nour is probably a micro / small enterprise, so DSA art. 20–28 do not apply except art. 24(3) `[[À COMPLÉTER : confirmer]]`.

### 3.9 `/delete-account` (required by Google Play)
- Steps in the app.
- Web request form → an email to the support address, with the request confirmed through the account's email address.
- What is deleted, and what is kept and why (pseudonymised accounting records, receipts kept by the mosque).
- Reminder that store subscriptions must be cancelled in the store.
- Time frame: 30 days.

### 3.10 `/subprocessors`
Table: name, service, data, location, transfer safeguard. Update date. Changes announced 30 days in advance (for mosques).

## 4. Technical fixes to the site

1. **Self-host Google Fonts** (`woff2` + `@font-face`) and GSAP / ScrollTrigger. No requests to `fonts.googleapis.com`, `fonts.gstatic.com` or `cdn.jsdelivr.net` should remain. Check in the Network tab.
2. Fix the console error on the legal pages: `Cannot read properties of null (reading 'style') at lerp` (the element is missing on those pages: guard against null).
3. Replace "Get early access" / "Obtenir un accès anticipé" on the legal pages with the download buttons (the app is live).
4. On the home page, fix "100% Donations redistributed" so it matches the real fee rule (see 3.5) `[[À COMPLÉTER]]`.
5. Footer on every page, `lang` and `dir` attributes on `<html>` set correctly for each language, anchor tables of contents, a printable version (print CSS).
6. Accessibility: headings in order, contrast, keyboard navigation of the language menu.

## 5. When you're done

- Run `scripts/check-legal-placeholders.sh` and give me the list of placeholders left.
- Check every page in fr, en, ar (RTL), ur (RTL) and ru on desktop and mobile, and send screenshots.
- Make sure no external request remains (except the App Store / Play Store links).
- Give me a summary: pages created, redirects, what still needs a lawyer's review.
- Open a PR against the main branch; **don't merge it and don't deploy**. A French lawyer (GDPR / consumer law) will review it before it goes live.
