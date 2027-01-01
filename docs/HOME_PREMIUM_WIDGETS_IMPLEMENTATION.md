# Premium home-screen widgets: implementation guide

**Audience:** the Claude agent implementing this feature.
**Scope:** nine Premium widgets for iOS and Android: prayer times, ayah of the day, tasbih and streak.
**Written:** 26 December 2026.

**This guide extends [HOME_WIDGETS_IMPLEMENTATION.md](HOME_WIDGETS_IMPLEMENTATION.md) ("the base guide").** Read it first. Its architecture, snapshot, Premium rule, links, setup and pitfalls all apply here and are not repeated. This guide adds only what is new.

**Do not start before Phase 1 of the base guide is finished and merged.** When this guide was written, that work was in progress and uncommitted on `feat/home-widgets`. Compare the names below with the code that was finally merged.

Items marked **[verify]** have not been tested in this project. Check them on a device.

---

## 1. The widgets

The owner supplies the Figma mockup with your task. If it is missing, ask for it before building layouts.

| # | Widget | Sizes | Interactive | Feasible |
|---|---|---|---|---|
| 1 | Prayer times | Medium, Large | No | Yes |
| 2 | Ayah of the day | Medium, Large | Large: play, `Aa` | Yes. Audio is the riskiest part. |
| 3 | Tasbih of the day | Small, Medium, Large | Yes, tap to count | Yes, with small backend work |
| 4 | Streak | Small, Medium | No | Yes, **after a backend change** (§3.1) |

The mockup shows eleven pictures for nine widgets, because the small streak widget appears in three states.

All nine are **Premium**. The small prayer widget from Phase 1 stays free and must not change.

### 1.1 Where the mockup and the product disagree

The numbers in the mockup are sample data. Follow this table, not the picture.

| Mockup | Reality | Do this |
|---|---|---|
| Streaks of 12, 22 and 104 | The server caps `current_streak` at **7** | §3.1 |
| Streak of 12 with Monday missed on a Thursday | Impossible: 12 days in a row would include Monday | Draw the real week (§7.3) |
| Tasbih targets of 100 | Targets come from `dhikrs.min_count`, 33 in the seed data | Use `min_count` |
| 32/100 drawn at about 45% | Wrong proportion | Draw the exact proportion |
| Duhr and Asr both at 17:54 | Placeholder | Use real times |
| `+10` everywhere | Differs by mosque; computed Maghrib is 0 | Use snapshot data, hide 0 |
| Countdown as `00 : 30 : 21` | Not available as a live system countdown | Base guide §6.3 |

---

## 2. Premium behaviour

Use the gate, the date rule and the two state views from the base guide (§4.3, §4.4, §8.2, §8.3). Every widget here requires Premium.

| Situation | What the widget shows |
|---|---|
| Premium active, even one day before it ends | Normal content |
| Never Premium, or cancelled and now ended | **Unlock with Premium**, opens the paywall |
| Auto-renewing, end date passed by less than 7 days | Normal content: it has probably renewed |
| Auto-renewing, end date passed by more than 7 days with no app launch | **Open Nour**, opens the app to refresh the status |
| Content missing or too old | **Open Nour** |

"Open Nour" is **never** shown as a countdown to the end of a subscription. It only means that the widget cannot confirm something without the app.

Further rules:

- The gate is checked first. A locked widget shows no personal data: no streak, no count, no mosque.
- Locked and Open Nour now need small, medium and large layouts. Design them as one family and get the owner's approval.
- On iOS, all sizes appear in the widget gallery for everyone. This cannot be avoided. The gallery preview shows sample content, not a lock.
- Taps on a locked tasbih or ayah widget open the paywall. No button is active.
- When Premium ends, keep any uncounted tasbih taps and still send them (§6.4).

---

## 3. Work needed before the widgets

### 3.1 Streak without the 7-day cap (backend)

`fn_mark_daily_activity` computes `least(7, current_streak + 1)`. Nothing above 7 is stored, so "22" and "104" cannot be shown today.

**Do not simply remove the cap.** Released app versions display `current_streak/7`, and would show "104/7". Add a second value instead.

One new idempotent migration, sorted after the latest one:

1. Add `profiles.streak_days integer not null default 0`: the full number of consecutive days.
2. Redefine `fn_mark_daily_activity`, starting from its **latest** definition, so that it also maintains `streak_days`. Keep `current_streak` capped at 7, as now.
3. **Never move `last_streak_date` backwards.** Today, marking yesterday after today has been counted sets the date back to yesterday, and the next day the streak restarts at 1. Late tasbih taps (§6.4) would make this more frequent.
4. When a day is completed late, compute the length of the run again from `daily_activity`, using rows with `streak_counted = true`, so that a filled gap joins both sides.
5. Backfill `streak_days` from the same rows. This restores the real streak of current users as far back as their history goes.
6. Prevent clients from writing `streak_days`. `profiles_self_update` lets users update their own row, so a column needs a guard trigger. Follow `fn_profiles_protect_premium_columns`. The guard must still allow the streak function itself, through the existing `nour.trusted` mechanism.
7. Check whether `current_streak` and `last_streak_date` have the same protection. Report the result to the owner.

Add SQL tests: first day, consecutive days, a gap, day 8 and beyond, a late day, two late days, backfill, and a forbidden client write.

In the app, add `streakDays` to `ProfileModel`. The "You're on the N days streak" message should use it, so that app and widget agree. Leave the weekly `/7` pill as it is unless the owner decides otherwise.

### 3.2 Counting tasbih from the widget (backend)

The app saves an **absolute** count with an upsert. A widget must send an **increment**, exactly once, or it could erase app progress or award ajr twice.

New migration:

- Table `widget_dhikr_batches (user_id, batch_id uuid, created_at)`, primary key `(user_id, batch_id)`. RLS enabled, no client policies.
- Function `fn_widget_add_dhikr(p_batch_id uuid, p_dhikr_id bigint, p_day date, p_delta int)`:
  - `security definer`, `set search_path = public`, user from `auth.uid()`, revoked from `public` and `anon`, granted to `authenticated`
  - validates the dhikr (active) and `p_delta` (positive, with a sensible maximum)
  - inserts the batch ID; if it already exists, changes nothing and returns the current row
  - adds to `current_count` in a single atomic upsert
  - returns a status and the new count
- If `p_day` is outside the server's allowed window (the user's local day ±1), return the status `expired`, not an error. The app then drops the batch.
- **Leave `fn_dhikr_progress_guard` active.** Do not set the trusted flag: the date limit and the daily cap must still apply.
- Existing triggers keep handling completion, ajr and the streak. Do not calculate ajr anywhere else.
- Delete old batch rows periodically, for example after 30 days, following an existing `pg_cron` pattern.

Do not require Premium in this function. Tasbih is a free feature of the app, and a user must not lose dhikr done before Premium ended.

### 3.3 Artwork

| Asset | Status |
|---|---|
| Single flame | `assets/images/illustration_10.png`, 319×439. Usable, but a larger export is preferable. |
| Group of flames | Can be composed from the single flame, as `RewardStreakFlame` does. A dedicated export will look closer to the mockup. |
| Smoke and small embers for streak 0 | **Not identified in the repository. Ask the owner.** |
| Green background pattern | **Ask for the export.** |
| Gold bead, lit and unlit | Reuse the style of `UIDhikrCounter`, or ask for an export |
| Mosque placeholder | Use a neutral icon when a mosque has no logo |

Artwork must be exported without text, for every size used. Do not cut assets out of the mockup image.

---

## 4. Shared technical base

### 4.1 Widget kinds and sizes

| iOS kind | Families | Android receivers (`…nour.widgets.`) |
|---|---|---|
| `NourPrayerWidget` (existing) | add `systemMedium`, `systemLarge` | `PrayerMediumWidgetReceiver`, `PrayerLargeWidgetReceiver` |
| `NourAyahWidget` | medium, large | `AyahMediumWidgetReceiver`, `AyahLargeWidgetReceiver` |
| `NourTasbihWidget` | small, medium, large | `TasbihSmallWidgetReceiver`, `TasbihMediumWidgetReceiver`, `TasbihLargeWidgetReceiver` |
| `NourStreakWidget` | small, medium | `StreakSmallWidgetReceiver`, `StreakMediumWidgetReceiver` |

The Premium check depends on the **size** for `NourPrayerWidget`: small is free, the others are not. Use one function for this on each platform, with a test.

Android sizes: small 2×2, medium 4×2, large 4×4, all with `resizeMode="none"`. Share the drawing code between receivers.

### 4.2 Snapshot additions

Add optional sections to the existing JSON document:

```json
{
  "v": 1,
  "mosque": { "name": "Annour Center Mulhouse", "logoFile": "…" },
  "days": [
    { "date": "2026-07-05", "dateLabel": "Sun, 18 Safar", "sunrise": "06:28", "jumua": "14:00" }
  ],
  "ayahs": [
    {
      "day": 20639, "surah": 94, "ayah": 6,
      "reference": "Ash-Sharh · 94:6",
      "arabic": "…", "translation": "…", "transliteration": null,
      "audioUrl": "https://…"
    }
  ],
  "tasbih": {
    "date": "2026-07-05",
    "items": [ { "id": 1, "arabic": "…", "name": "SubhanAllah", "target": 33, "count": 16 } ],
    "appliedBatches": []
  },
  "streak": { "days": 22, "lastCounted": "2026-07-04", "completed": ["2026-06-29", "…", "2026-07-04"] }
}
```

Values are examples. `day` in `ayahs` is the number of whole UTC days since 1970-01-01. Add a `date` field to each prayer row, linking it to its entry in `days`.

- **Keep `v` at 1.** After an app update, the new native code reads the old document until the app is next opened. If the version changed, the free prayer widget would needlessly show "Open Nour". New fields must be optional on both sides.
- A missing section affects only the widgets that need it.
- All labels are translated and formatted in Dart.
- Extend `HomeWidgetSnapshotModel.sameContentAs`, `fromJson`, the presenter and its tests. A forgotten comparison means the widget silently stops updating.
- Reload only the widgets whose section changed.
- Apply the base guide's rule (§5.4) to each section: a loading or failed state never overwrites good data.
- Clear every section, saved file and pending counter when the session ends (§6.4 for the order).

**Privacy.** The base guide's list still applies. The mosque name and logo are now included, because the large widget shows them. A mosque can reveal religion and location, so write this section only when Premium is active, and remove it when no mosque is selected.

### 4.3 When each widget changes by itself

| Widget | Changes at |
|---|---|
| Prayer times | Each prayer |
| Ayah | Midnight **UTC**, as the app's daily verse does |
| Tasbih | Local midnight (back to 0), and each tap |
| Streak | Local midnight |
| All | `accessUntil`, and the end of the data |

On iOS, these are timeline entries over about 72 hours, rebuilt daily. On Android, pass the same moments to `scheduleWidgetUpdates` for each receiver. Calculate local midnight from calendar dates, not by adding 24 hours.

### 4.4 Taps

| Tap | Link |
|---|---|
| Prayer times | `/widget/prayer` |
| Ayah, outside its buttons | `/daily-ayah` |
| Tasbih, outside its buttons | `/dhikr/{id}` |
| Streak | `/widget/streak`, which already opens Home |
| Locked | `/premium?ctx=widget` |

All on `https://nour-community.com`, handled by the existing listener. Links only open a screen; they never count, play or buy anything.

### 4.5 Interaction and fonts

- **iOS:** buttons in widgets need iOS 17. On iOS 16 the same layout is shown without buttons, and a tap opens the app. Do not raise the minimum version.
- **Android:** use Glance's `actionRunCallback`.
- **Custom vibration and sound feedback are not available** when tapping a widget.
- **Arabic text:** use `AmiriQuran-Regular.ttf`, already in the app and licensed under SIL OFL. On iOS, bundle it in the extension. On Android, Glance cannot draw a custom font, so render the text to a bitmap with `HomeWidgetFonts.textBitmap`, included in `home_widget` 0.11.0. **[verify]** correct joining, vowel marks and line spacing, and set a content description, since the image contains no readable text.
- **Other text:** system font, unless the owner confirms the Saans licence (base guide §8.1).
- Keep bitmaps at display size. Android limits the total bitmap memory of a widget, and iOS limits the memory of an extension.

---

## 5. Prayer times and ayah

### 5.1 Prayer times, medium

- Top: "Next prayer" and the mosque name. Hide the name when the times are computed.
- Middle: next prayer, its time and `+N`.
- Bottom: the five prayers of the day. The next one is highlighted with its artwork from Phase 1.

The mockup has no countdown at this size. Do not add one.

### 5.2 Prayer times, large

- Top: mosque logo and name, and the date
- Centre: "Next prayer", name, time, `+N`
- List of five prayers. The next one has a gold background and the live countdown (base guide §6.3 and §7.2).
- Bottom: Chourouk (sunrise) and Jumu'a. Hide a value that is not known.

Rules for both sizes:

- **After Isha, show the next day's list.** The displayed day is always the day of the next prayer, so the highlighted row is always in the list. Never highlight tomorrow's Fajr in today's list.
- If fewer than five prayers are known for that day, use the Open Nour view.
- Hijri date: use `HijriTool` and `HijriStrings.monthName`. Like the app, it changes at midnight.
- Jumu'a: use the same source as `PrayerTimesPresenter`, for the coming Friday.
- Logo: Flutter downloads it, reduces it to about 100×100 pixels and saves it in the shared storage. The widget never uses the network. If the download fails, use the placeholder.
- Without a principal mosque, show the date alone at the top, with no empty logo.

### 5.3 Ayah of the day: content

`QuranTool.getDailyVerse(date:)` already returns the same verse for everyone on a given UTC day and accepts a date. Generate **30 days** in advance, so the widget works offline and always matches the app's Daily Ayah page. Pass a UTC date.

Text comes from the bundled `quran` package. German and Malay have no translation there and fall back to English, as they do in the app. Tell the owner, but do not add a new source.

### 5.4 Ayah of the day: fitting the text

The verse is chosen from the whole Quran. Measured on the bundled data:

- half of the verses have more than 54 Arabic letters (without vowel marks), and the longest has 695;
- the English translation exceeds 120 characters for 47% of verses and 200 for 20%.

So many verses do not fit in the medium widget, and a few fit in none.

**Never cut a verse or add "…" to it.** Try these in order, and use the first that fits:

1. Arabic and translation at the normal size
2. Both, at a smaller size, down to a readable minimum
3. Arabic only
4. Reference and "Read today's ayah" (new string), which opens the app

Never show the translation without the Arabic text. The same check must be used on both platforms, with real text measurement, not a character count.

**Option for the owner:** a curated list of short verses would look better and avoid verses that need context. It would change the Daily Ayah for the whole app, so do not do it without approval.

### 5.5 `Aa` button, large

In the app's reader, this icon toggles the transliteration. The mockup does not explain it, so use the same meaning: it switches between translation and transliteration.

- The transliteration is not bundled; the app downloads it by surah. Prepare it for today and the next 6 days, when online.
- Hide the button when no transliteration is available, and in Arabic.
- Store the choice locally on the device.

### 5.6 Play button, large

This is the most uncertain part. **Build a small prototype on real devices before the final design.** Everything else can ship without it.

**iOS 17 and later**

- Use an intent conforming to `AudioPlaybackIntent`, included in both the app and extension targets. Apple documents that the system then runs it **in the app's process**. The project already has the `audio` background mode.
- The app process may start without a usable Flutter engine. Play with a small native `AVPlayer` in the `Runner` target, not through Dart. **[verify]**
- `just_audio` and the native player would share one process and one audio session, so the system will not necessarily stop one for the other. Add a method channel so that each pauses the other. Respect the existing rules in `AppAudioSession` and `AudioOwner`.

**Android**

- Use a native foreground service of type `mediaPlayback`, with Media3, a media session and audio focus. The permission is already declared. Android documents an exemption allowing a foreground service to start after the user taps a widget.
- Use the Media3 version that `just_audio` already brings in.
- Do not reuse the app's `AudioService`, which belongs to the Flutter player.

**Both**

- Use the URL from the snapshot, generated with the user's current reciter (`playbackReciterProvider`). Accept only `https` and the hosts returned by `getVerseAudioUrl`.
- Button states: play, pause, unavailable. Return to "play" at the end, on error and on interruption. If the app process is killed, the button must not stay on "pause".
- Offline: show the unavailable state. Do not fail silently.
- Playing from the widget gives **no ajr** and does not mark the ayah as read.
- On iOS 16, the button opens `/daily-ayah`.

If the prototype is not reliable, make the button open the Daily Ayah page and report it to the owner.

---

## 6. Tasbih of the day

### 6.1 Which dhikr

The app has no "tasbih of the day" today. The mockup shows four dots and starts with SubhanAllah, Alhamdulilah and Allahu Akbar. Use the **first four active dhikrs ordered by ID**, the same every day. In the seed data, the fourth is La ilaha illallah.

Take the target from `min_count`. The name and meaning come from `DhikrModel` in the app's language.

### 6.2 Layouts

| Size | Content |
|---|---|
| Small | Ring of beads, count, "of 33", name |
| Medium | Count, Arabic, name, line of beads, dots |
| Large | Arabic, name, ring, count, dots, three progress rows |

- Draw one bead per count when the target is 33 or less. For a larger target, draw 33 beads in proportion.
- The app allows several rounds. Show the count within the current round: `count == 0 ? 0 : ((count - 1) % target) + 1`. Never use this displayed value for saving.
- Progress rows are gold while in progress and green (`pastelGreen` `#00A280`) once the first round is complete.
- The large widget shows three rows at a time. Make sure that the selected dhikr is always visible.
- When a round ends, move to the next dhikr that is not complete. If all four are complete, stay on the current one and allow further rounds.

### 6.3 Counting

- The ring or line of beads is one large button that adds 1. Everything outside it opens the app.
- The dots form one button that moves to the next dhikr. Give it a comfortable tap area, even if the dots look small.
- A widget counter is slower than the app: each tap reloads the widget. It suits calm counting. **Test rapid tapping on real devices and report how many taps are lost or delayed.**
- On iOS, use `invalidatableContent` on the count only if it looks good.

### 6.4 Saving without losing or doubling

Two values are kept apart:

- the **snapshot** holds the server count and is written only by Flutter;
- the **pending taps** are written only by native code.

Displayed count = server count + pending taps for today that are not listed in `appliedBatches`.

1. A tap adds 1 to the open batch for that dhikr and local date. Each batch has its own UUID.
2. When the app opens or resumes, Flutter asks native code to **close** the open batches. Later taps go into a new batch.
3. Flutter sends the closed batches, oldest first, with `fn_widget_add_dhikr`. Repeating a call is safe.
4. Flutter writes the new server count **and** the batch ID in `appliedBatches`, in a single snapshot write.
5. Flutter tells native code to delete that batch, then removes the ID at the next sync.

An interruption at any step neither loses nor doubles a tap.

Rules:

- **One native component owns the pending store**, on each platform. Flutter reaches it through a method channel and never edits the data itself.
- On iOS, the app and the extension are separate processes. Protect the store with a file lock in the App Group container. `UserDefaults` alone cannot make read-then-write safe between processes.
- On Android, serialise access and write synchronously.
- Attach the current session to the store through a random local ID, not the user ID. Never send one account's taps to another account.
- On logout, send the pending taps **before** the session ends, if online. Then delete them.
- Do not send taps from the widget itself, and do not refresh the Supabase session from a background process. Two processes refreshing the same session can sign the user out.
- Taps older than the server's window (about one day) are dropped. The user will not receive ajr for them. This limit protects the streak from being filled in afterwards. Do not work around it.
- Consequence to explain to the owner: ajr and streak update **when the app is next opened**, not at each tap. A user who only uses the widget for several days will not keep the streak.

**The app's dhikr page needs a change.** It saves an absolute count from its own state. If the user counts in the widget while the page is open in the background, the page would later overwrite those taps. On resume, send the batches, reload the count, then add only the page's own unsaved increment. Test this case.

### 6.5 New day

At local midnight, show 0. If `tasbih.date` is not today, ignore its counts. Keep yesterday's pending taps for sending.

---

## 7. Streak

### 7.1 Streak value on a given day

A streak is broken by time alone, and the server value does not change until the next activity. Native code must therefore calculate it for the local date of each entry:

- `lastCounted` is today or yesterday → show `days`
- otherwise → show **0**

`lastCounted` is a calendar date, so compare dates, not times. If it is later than today, for example after travelling, treat it as today. The family feature on the server already uses the same rule.

### 7.2 Small widget: three states

| State | Title | Artwork | Mockup position |
|---|---|---|---|
| **No streak**, `0` | "Relight your flame" | Two small embers with smoke | Bottom right |
| **Streak**, `1` to `29` | "Mashallah!" | One large flame | Above it ("22") |
| **Long streak**, `30` and more | "Mashallah!" | Group of flames | To its left ("104") |

The mockup only shows that 22 has one flame and 104 has several. **The limit of 30 days is a proposal: ask the owner to confirm it.** Keep it as one named constant per platform and test 0, 1, 29, 30 and 104.

- The flame is cut by the bottom-right corner on purpose. Follow the mockup.
- The number must fit up to four digits, by shrinking slightly.
- Use proper plural forms for "Streak days" in all 11 languages, including Arabic and Russian. Dart must prepare both the label for the current value and the label for 0, because native code can switch to 0 by itself.
- In right-to-left languages, mirror the layout but do not flip the flame.
- A streak that is still active but not yet completed today looks the same. Do not add a warning state that is not in the design.

### 7.3 Medium widget

"This week", the number, "Streak days", the flames and seven day circles from Monday to Sunday.

Colours match `UIStreakDay`:

| Day | Look |
|---|---|
| Completed | Green, filled |
| Completed, but the next day was skipped | Gold, filled |
| Today, not completed yet | White, filled, black letter |
| Past, missed | Red outline |
| Future | Grey outline |

Use the rule of `_weekStates` in `dashboard_page.dart`, but with `streak_days` instead of the capped value. **Move that logic to a shared pure function** instead of copying it into Dart a second time. Native code needs the same calculation for each date, so test Dart, Swift and Kotlin with the same JSON cases, including Monday, Sunday and a broken streak.

- The day letters come from Dart, in the app's language.
- For a streak of 0, the mockup has no medium version. Use the embers artwork and the "Relight your flame" title from the small widget, keep the week row, and show the result to the owner.
- For any other value, use the group of flames as in the mockup.

### 7.4 Updating

Reload when `streakDays` or `lastStreakDate` changes in `profileProvider`, or `completedDays` in `rewardProvider`, which are live while the app is open. `completed` holds the completed days of the current week, so that days outside the current run are not drawn as missed. If the profile failed to load, keep the previous section: never write 0 because data is missing.

---

## 8. Design rules

- **Background:** a green gradient at the top (`bgPriGreen` `#404F3B` to `#272E22`, `bgSecondaryGreen` `#2C3427`) fading to `bgPrimary` `#101010`, with the pattern at low opacity.
- **Text:** white, `textParagraph` (white at 60%) and `textYellow` `#E8C570`.
- **Bars, chips and buttons:** `yellow` `#C59F54`, `pastelGreen` `#00A280`, `green` `#135911`, `red` `#FF5454`.
- Extend the tokens file created in Phase 1. Do not scatter colours in the views.
- Do not rely on colour alone. Completed and missed days also need a spoken description.
- iOS tinted and clear styles can remove the background. The flame, the beads and the day states must remain recognisable in one colour. **[verify]**
- StandBy and CarPlay can show small iOS widgets. Check that they remain readable. **[verify]**
- Spoken labels: "Streak, 22 days", "SubhanAllah, 16 of 33, add one", "Play today's ayah".
- Check large text sizes, right-to-left layouts in Arabic and Urdu, and long names in Bengali and Russian.
- Keep times, counts and `94:6` left-to-right.

New strings go in all 11 ARB files with the `home_widget_` prefix, as in Phase 1. This includes "Ayah of the day", "Tasbih of the day", "of {n}", "This week", "Mashallah!", "Relight your flame", "Streak days" and "Read today's ayah". Have religious wording checked by a native speaker.

---

## 9. Pitfalls

| Pitfall | Prevention |
|---|---|
| Streak never goes above 7 | §3.1 first |
| Old app versions show "104/7" | New column, old one unchanged |
| Streak lost after a late sync | `last_streak_date` never goes back |
| Broken streak still shown | Date check at midnight (§7.1) |
| Tasbih counted twice after a network error | Batch IDs (§3.2) |
| Widget taps erased by the app | Increments, and the dhikr page change (§6.4) |
| User signed out at random | No Supabase session in the widget |
| Verse cut in the middle | Fitting order (§5.4) |
| Widget and app show different verses | UTC day on both |
| Two recitations at once | Players pause each other (§5.6) |
| Free widget broken by an app update | `v` stays at 1 (§4.2) |
| Free widget locked by mistake | Size-based check, tested |

---

## 10. Tests

**Backend:** both migrations, with the cases of §3.1 and §3.2: duplicate batch, two simultaneous batches, expired day, daily cap, other user's data, anonymous access.

**Dart:** each new snapshot section, reading an old Phase 1 document, partial failures, daily verse dates, week states, batch sending with an interruption after each step, logout and account change.

**Native, with shared JSON cases:** the Premium gate for all nine widgets, streak states, the week row, tasbih rounds, new day, the prayer day after Isha, text fitting with verses 2:282 and 94:6, and simultaneous taps and sync.

**On devices:**

- [ ] All eleven mockup pictures compared side by side, with the exceptions of §1.1
- [ ] Every widget in the Premium, Locked and Open Nour states
- [ ] The free small prayer widget is unchanged for a free account
- [ ] Purchase and restore unlock the widgets; an expired subscription locks them
- [ ] 100 quick tasbih taps, then app opening: count and ajr are exact
- [ ] Tasbih offline, across midnight, after a restart, and with the dhikr page open in the background
- [ ] Streak passing 7, reaching the flame limit, and broken without opening the app
- [ ] Audio with the app closed, on the lock screen, during a call, offline, and while the Quran player is active
- [ ] iOS 16 without buttons; iOS 17 and a recent version with them
- [ ] Android 8, 12 and 14 or later, including a Samsung or Xiaomi device if available
- [ ] Arabic, Urdu, Bengali and Russian; large text; screen reader

Run `flutter analyze`, `flutter test`, the SQL tests and a **release** build on each platform. State clearly in each PR what was not tested.

---

## 11. Delivery order

Separate PRs, in this order:

1. **Streak backend** and the `streakDays` field in the app
2. **Snapshot sections, kinds, Locked and Open Nour** in all sizes
3. **Prayer times** medium and large, and **streak** small and medium
4. **Ayah** medium and large, without audio
5. **Tasbih:** backend, native store, dhikr page change, then the three widgets
6. **Ayah audio**, after a successful prototype

Each step can be released on its own. Do not register a widget before it is finished: it would appear in the users' gallery.

Migrations must be applied to the server **before** the app version that needs them. Do not apply them to production yourself; ask the owner.

### Needed from the owner

- [ ] Figma mockup and the assets of §3.3
- [ ] Agreement to store streaks above 7
- [ ] Flame limit: 30 days?
- [ ] The four dhikrs of §6.1, with a target of 33
- [ ] Verses from the whole Quran, or a curated list?
- [ ] The meaning of `Aa`, if it differs from §5.5
- [ ] Approval of Locked, Open Nour and the medium streak at 0

### Done when

- All nine widgets work on iOS and Android and match the mockup, apart from the listed exceptions.
- Tasbih taps are neither lost nor doubled within the server's window.
- Paying users are not locked out by a late renewal, and free users see a clear Premium invitation.
- Every item of §10 has passed, or is reported as not tested.

---

## References

- [Apple: adding interactivity to widgets](https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities)
- [Apple: AudioPlaybackIntent](https://developer.apple.com/documentation/appintents/audioplaybackintent)
- [Android: starting foreground services from the background](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start)
- [Android: Glance and RemoteViews](https://developer.android.com/develop/ui/compose/glance/interoperability)
- [home_widget](https://pub.dev/packages/home_widget)
