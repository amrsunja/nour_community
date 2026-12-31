import SwiftUI
import WidgetKit
import XCTest

/// Premium widgets. Cases shared with Dart and Android:
/// `test/fixtures/home_widgets/`.
final class PremiumWidgetsTests: XCTestCase {
  private func fixture<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: name, withExtension: "json"), name)
    return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
  }

  // MARK: Access

  private struct PremiumCase: Decodable {
    let name: String
    let snapshot: String?
    let now: Int64
    let expected: [String: String]
  }

  func testPremiumStates() throws {
    let cases: [PremiumCase] = try fixture("premium_cases")
    XCTAssertFalse(cases.isEmpty)
    for c in cases {
      let snapshot = WidgetSnapshot.decode(c.snapshot)
      let now = Date(epochMilliseconds: c.now)
      func name<T>(_ content: WidgetContent<T>) -> String {
        switch content {
        case .content: return "content"
        case .locked: return "locked"
        case .refresh: return "refresh"
        }
      }
      for (key, expected) in c.expected {
        let parts = key.split(separator: "_").map(String.init)
        let size: WidgetSize = parts[1] == "small" ? .small : parts[1] == "medium" ? .medium : .large
        let state: String
        switch parts[0] {
        case "prayer":
          // Only the date rules are tested here, so the timezone check of
          // computed times doesn't matter (every row comes from a mosque).
          switch PrayerEntry.resolve(snapshot, at: now, size: size).state {
          case .prayer: state = "content"
          case .locked: state = "locked"
          case .refresh: state = "refresh"
          }
        case "ayah": state = name(WidgetContent(snapshot, at: now) { AyahContent($0, at: now) })
        case "tasbih":
          state = name(
            WidgetContent(snapshot, at: now) { s in
              s.tasbih.flatMap { TasbihState($0, taps: .init(), today: LocalDay(now)) }
            })
        case "streak":
          state = name(
            WidgetContent(snapshot, at: now) { s in
              s.streak.map { StreakContent($0, today: LocalDay(now)) }
            })
        default: return XCTFail("unknown widget \(key)")
        }
        XCTAssertEqual(state, expected, "\(c.name): \(key)")
      }
    }
  }

  func testOnlyTheSmallPrayerWidgetIsFree() {
    for kind in WidgetKind.allCases {
      for size in [WidgetSize.small, .medium, .large] {
        XCTAssertEqual(
          WidgetAccess.requiresPremium(kind, size), !(kind == .prayer && size == .small))
      }
    }
  }

  // MARK: Prayer

  private struct PrayerDayCases: Decodable {
    struct Case: Decodable {
      let name: String
      let now: Int64
      let date: String
      let next: String
      let dateLabel: String
    }
    let snapshot: String
    let cases: [Case]
  }

  func testPrayerDay() throws {
    let fixture: PrayerDayCases = try fixture("prayer_day_cases")
    let snapshot = try XCTUnwrap(WidgetSnapshot.decode(fixture.snapshot))
    for c in fixture.cases {
      let entry = PrayerEntry.resolve(snapshot, at: Date(epochMilliseconds: c.now), size: .large)
      let day = try XCTUnwrap(entry.day, c.name)
      XCTAssertEqual(day.next.slot.rawValue, c.next, c.name)
      XCTAssertEqual(day.day?.dateLabel, c.dateLabel, c.name)
      XCTAssertEqual(day.prayers.map(\.day), Array(repeating: c.date, count: 5), c.name)
      XCTAssertTrue(day.prayers.contains(day.next), c.name)
    }
  }

  // MARK: Streak

  private struct StreakCase: Decodable {
    let name: String
    let days: Int
    let lastCounted: String?
    let completed: [String]?
    let today: String
    let streak: Int
    let art: String
    let week: [String]
  }

  func testStreak() throws {
    for c in try fixture("streak_cases", as: [StreakCase].self) {
      let state = StreakState(
        days: c.days, lastCounted: LocalDay(c.lastCounted),
        completed: (c.completed ?? []).compactMap { LocalDay($0) },
        today: try XCTUnwrap(LocalDay(c.today)))
      XCTAssertEqual(state.days, c.streak, c.name)
      XCTAssertEqual(state.artwork.rawValue, c.art, c.name)
      XCTAssertEqual(state.week.map(\.rawValue), c.week, c.name)
    }
  }

  // MARK: Tasbih

  private struct TasbihCase: Decodable {
    struct Row: Decodable, Equatable {
      let total: Int
      let round: Int
      let beads: Int
      let completed: Bool
    }
    struct Pending: Decodable {
      let id: String
      let session: String
      let dhikrId: Int
      let day: String
      let count: Int
    }
    struct Expected: Decodable {
      let selected: Int
      let rows: [Row]
      let visible: [Int]
      let afterTap: Int
    }
    let name: String
    let tasbih: WidgetSnapshot.Tasbih
    let pending: [Pending]
    let today: String
    let stored: Int?
    let expected: Expected
  }

  func testTasbih() throws {
    for c in try fixture("tasbih_cases", as: [TasbihCase].self) {
      let taps = TapStore.Content(
        batches: c.pending.map {
          .init(
            id: $0.id, session: $0.session, dhikrId: $0.dhikrId, day: $0.day, count: $0.count,
            closed: true)
        }, selected: c.stored, selectedDay: c.today)
      let state = try XCTUnwrap(
        TasbihState(c.tasbih, taps: taps, today: try XCTUnwrap(LocalDay(c.today))), c.name)
      XCTAssertEqual(state.selected.item.id, c.expected.selected, c.name)
      XCTAssertEqual(
        state.rows.map {
          TasbihCase.Row(
            total: $0.total, round: $0.round, beads: $0.litBeads, completed: $0.completed)
        }, c.expected.rows, c.name)
      XCTAssertEqual(state.visible.map(\.item.id), c.expected.visible, c.name)
      XCTAssertEqual(state.selectedAfterTap, c.expected.afterTap, c.name)
    }
  }

  private func temporaryStore() -> TapStore {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
    return TapStore(folder: folder)
  }

  private func tasbih(session: String = "s1", date: String = "2026-12-26", target: Int = 33)
    -> WidgetSnapshot.Tasbih
  {
    .init(
      date: date, session: session,
      items: (1...4).map {
        .init(id: $0, arabic: "", name: "D\($0)", target: target, ofLabel: "", count: 0)
      }, appliedBatches: [])
  }

  func testTapsAreNeitherLostNorDoubledBetweenConcurrentWriters() throws {
    let store = temporaryStore()
    let tasbih = tasbih(target: 1000)
    let today = try XCTUnwrap(LocalDay("2026-12-26"))
    var sent = 0
    let lock = NSLock()
    // Taps while the app closes and deletes batches at the same time.
    DispatchQueue.concurrentPerform(iterations: 400) { index in
      if index % 40 == 0 {
        guard let batches = try? store.close(session: "s1") else { return XCTFail("close") }
        // Only this thread's share: another closer may hold the same batches.
        lock.lock()
        let mine = batches.filter { batch in store.read().batches.contains { $0.id == batch.id } }
        sent += mine.reduce(0) { $0 + $1.count }
        try? store.delete(ids: Set(mine.map(\.id)))
        lock.unlock()
      } else {
        XCTAssertEqual(try? store.tap(tasbih, today: today), true)
      }
    }
    XCTAssertEqual(sent + store.read().batches.reduce(0) { $0 + $1.count }, 390)
  }

  func testTapsAfterClosingGoIntoANewBatch() throws {
    let store = temporaryStore()
    let today = try XCTUnwrap(LocalDay("2026-12-26"))
    _ = try store.tap(tasbih(), today: today)
    _ = try store.tap(tasbih(), today: today)
    let closed = try store.close(session: "s1")
    XCTAssertEqual(closed.map(\.count), [2])
    _ = try store.tap(tasbih(), today: today)
    XCTAssertEqual(store.read().batches.map(\.count), [2, 1])
    // A batch keeps its id until it is deleted: sending it again is safe.
    XCTAssertEqual(try store.close(session: "s1").first?.id, closed.first?.id)
    try store.delete(ids: [closed[0].id])
    XCTAssertEqual(store.read().batches.map(\.count), [1])
  }

  func testTapsOfAnotherAccountAreErased() throws {
    let store = temporaryStore()
    let today = try XCTUnwrap(LocalDay("2026-12-26"))
    _ = try store.tap(tasbih(session: "old"), today: today)
    XCTAssertEqual(try store.close(session: "new"), [])
    XCTAssertEqual(store.read().batches, [])
  }

  func testDotsSelectTheNextDhikrAndTheChoiceEndsWithTheDay() throws {
    let store = temporaryStore()
    let today = try XCTUnwrap(LocalDay("2026-12-26"))
    try store.selectNext(tasbih(), today: today)
    func selected(_ day: LocalDay) -> Int? {
      TasbihState(tasbih(), taps: store.read(), today: day)?.selected.item.id
    }
    XCTAssertEqual(selected(today), 2)
    XCTAssertEqual(selected(LocalDay(number: today.number + 1)), 1)
  }

  // MARK: Dates

  func testLocalMidnightsAcrossDaylightSaving() throws {
    let paris = try XCTUnwrap(TimeZone(identifier: "Europe/Paris"))
    let format = ISO8601DateFormatter()
    // 27 → 28 March 2027 at midnight, then a 23-hour day.
    let now = try XCTUnwrap(format.date(from: "2027-03-27T11:00:00Z"))
    XCTAssertEqual(
      WidgetDates.midnights(after: now, timeZone: paris).map(format.string(from:)),
      ["2027-03-27T23:00:00Z", "2027-03-28T22:00:00Z", "2027-03-29T22:00:00Z"])
    XCTAssertEqual(LocalDay(now, in: paris).text, "2027-03-27")
    XCTAssertEqual(LocalDay("2026-12-26")?.weekdayIndex, 5)
    XCTAssertNil(LocalDay("nothing"))
  }

  func testAyahChangesAtUtcMidnight() {
    let now = Date(timeIntervalSince1970: 1_798_293_600)
    let first = WidgetDates.utcMidnights(after: now)[0]
    XCTAssertEqual(first.timeIntervalSince1970.truncatingRemainder(dividingBy: 86400), 0)
    XCTAssertEqual(LocalDay.utcDay(of: first), LocalDay.utcDay(of: now) + 1)
    XCTAssertEqual(LocalDay.utcDay(of: first.addingTimeInterval(-1)), LocalDay.utcDay(of: now))
  }

  // MARK: Audio

  func testOnlyTheRecitationHostIsPlayed() {
    XCTAssertNotNil(AyahAudio.url(from: "https://cdn.islamic.network/quran/audio/128/ar.alafasy/1.mp3"))
    for bad in [
      nil, "", "http://cdn.islamic.network/1.mp3", "https://evil.example/1.mp3",
      "https://cdn.islamic.network.evil.example/1.mp3", "https://x@evil.example/1.mp3", "file:///1.mp3",
    ] { XCTAssertNil(AyahAudio.url(from: bad), bad ?? "nil") }
  }

  func testAudioStateEndsByItself() {
    let now = Date()
    let playing = AyahAudioState.playing(day: 5, until: now.addingTimeInterval(10))
    XCTAssertEqual(playing.at(now, day: 5), playing)
    XCTAssertEqual(playing.at(now, day: 6), .idle)
    XCTAssertEqual(playing.at(now.addingTimeInterval(10), day: 5), .idle)
  }

  // MARK: Verse layout

  private struct AyahText: Decodable {
    let reference: String
    let surah: Int
    let ayah: Int
    let arabic: String
    let translation: String
  }

  func testArabicFontIsInTheBundle() {
    XCTAssertEqual(ArabicFont.uiFont(20)?.fontName, "AmiriQuran-Regular")
  }

  /// Boxes left for the text on the smallest iPhones.
  func testVersesNeverOverflow() throws {
    let medium = CGSize(width: 262, height: 88)
    let large = CGSize(width: 262, height: 215)
    for text in try fixture("ayah_texts", as: [AyahText].self) {
      for (box, maxArabic) in [(medium, CGFloat(25)), (large, 25)] {
        guard
          let fit = AyahFit.resolve(
            arabic: text.arabic, translation: text.translation, in: box, maxArabic: maxArabic,
            maxTranslation: 14)
        else {
          XCTAssertEqual(text.ayah == 282 || text.ayah == 35 || text.ayah == 255, true, text.reference)
          continue
        }
        var height = AyahFit.arabicHeight(text.arabic, fit.arabic, box.width)
        if let size = fit.translation {
          height +=
            AyahFit.gap(fit.arabic)
            + AyahFit.height(text.translation, AyahFit.translationFont(size), box.width)
        }
        XCTAssertLessThanOrEqual(height, box.height, text.reference)
        XCTAssertGreaterThanOrEqual(fit.arabic, AyahFit.minArabic)
      }
    }
    let texts = try fixture("ayah_texts", as: [AyahText].self)
    let long = try XCTUnwrap(texts.first { $0.ayah == 282 })
    XCTAssertNil(
      AyahFit.resolve(
        arabic: long.arabic, translation: long.translation, in: large, maxArabic: 25,
        maxTranslation: 14))
    let short = try XCTUnwrap(texts.first { $0.surah == 94 })
    XCTAssertNotNil(
      AyahFit.resolve(
        arabic: short.arabic, translation: short.translation, in: medium, maxArabic: 25,
        maxTranslation: 14)?.translation)
  }

  // MARK: Rendering

  private static let sizes: [(WidgetSize, String, CGSize)] = [
    (.small, "small", CGSize(width: 158, height: 158)),
    (.medium, "medium", CGSize(width: 338, height: 158)),
    (.large, "large", CGSize(width: 338, height: 354)),
  ]

  @MainActor
  private func render<V: View, B: View>(
    _ name: String, _ size: CGSize, rtl: Bool, view: V, background: B
  ) throws {
    let content = ZStack {
      background
      view
    }
    .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
    .frame(width: size.width, height: size.height)
    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    let renderer = ImageRenderer(content: content)
    renderer.scale = 3
    let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
    attachment.name = "premium_\(name)"
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  @MainActor
  private func render<T, C: View>(
    _ name: String, _ size: CGSize, _ widget: PremiumWidgetView<T, C>
  ) throws {
    try render(
      name, size, rtl: widget.snapshot?.rtl ?? false, view: widget.inner,
      background: widget.background)
  }

  /// Every widget with the mockup's data, attached to the test report.
  @MainActor
  func testRenderPremiumWidgets() throws {
    for name in ["streak_flame", "streak_flames", "streak_embers", "premium_pattern"] {
      XCTAssertNotNil(UIImage(named: name, in: .nourWidgets, with: nil), name)
    }
    for (language, snapshot) in ["en": Self.mockup(rtl: false), "ar": Self.mockup(rtl: true)] {
      let rtl = snapshot.rtl
      let today = try XCTUnwrap(LocalDay("2026-12-24"))
      let now = Date()
      for (size, label, box) in Self.sizes {
        if size != .small {
          let entry = PrayerEntry.resolve(snapshot, at: now, size: size)
          XCTAssertNotNil(entry.day)
          let widget = PrayerWidgetView(entry: entry, size: size)
          try render(
            "\(language)_prayer_\(label)", box, rtl: rtl,
            view: widget.content(WidgetTexts(snapshot: snapshot)), background: widget.background)
          for ayah in snapshot.ayahs {
            let content = AyahContent(
              ayah: ayah, audio: ayah.ayah == 14 ? .idle : .playing(day: 0, until: now),
              showsTransliteration: false)
            try render(
              "\(language)_ayah_\(ayah.surah)_\(ayah.ayah)_\(label)", box,
              AyahWidgetView.make(
                .init(date: now, snapshot: snapshot, state: .content(content)), size))
          }
        }
        let state = try XCTUnwrap(
          snapshot.tasbih.flatMap { TasbihState($0, taps: .init(), today: today) })
        try render(
          "\(language)_tasbih_\(label)", box,
          TasbihWidgetView.make(.init(date: now, snapshot: snapshot, state: .content(state)), size))
        if size != .large {
          for days in [0, 1, 22, 104, 1234] {
            let content = StreakContent(
              .init(
                days: days, lastCounted: "2026-12-23", label: rtl ? "يومًا متتاليًا" : "Streak days",
                labelZero: rtl ? "يوم متتالٍ" : "Streak days"), today: today)
            try render(
              "\(language)_streak_\(days)_\(label)", box,
              StreakWidgetView.make(
                .init(date: now, snapshot: snapshot, state: .content(content)), size))
          }
        }
        try render(
          "\(language)_locked_\(label)", box,
          TasbihWidgetView.make(.init(date: now, snapshot: snapshot, state: .locked), size))
        try render(
          "\(language)_refresh_\(label)", box,
          StreakWidgetView.make(.init(date: now, snapshot: snapshot, state: .refresh), size))
      }
    }
    // Gallery samples.
    let sample = PrayerEntry.sample()
    for (size, label, box) in Self.sizes where size != .small {
      let widget = PrayerWidgetView(entry: sample, size: size)
      try render(
        "sample_prayer_\(label)", box, rtl: false, view: widget.content(WidgetTexts(snapshot: nil)),
        background: widget.background)
      try render(
        "sample_ayah_\(label)", box,
        AyahWidgetView.make(.init(date: Date(), snapshot: nil, state: .content(.sample)), size))
      try render(
        "sample_tasbih_\(label)", box,
        TasbihWidgetView.make(.init(date: Date(), snapshot: nil, state: .content(.sample)), size))
    }
    try render(
      "sample_streak_medium", Self.sizes[1].2,
      StreakWidgetView.make(.init(date: Date(), snapshot: nil, state: .content(.sample)), .medium))
  }

  private static func mockup(rtl: Bool) -> WidgetSnapshot {
    let start = Int64(Date().timeIntervalSince1970 * 1000) + 1_821_000
    let names =
      rtl ? ["الفجر", "الظهر", "العصر", "المغرب", "العشاء"] : ["Fajr", "Duhr", "Asr", "Maghrib", "Isha"]
    let times = ["05:03", "13:54", "17:54", "21:14", "22:30"]
    let slots: [WidgetSnapshot.Prayer.Slot] = [.fajr, .dhuhr, .asr, .maghrib, .isha]
    let texts: [String: String] =
      rtl
      ? [
        "nextPrayer": "الصلاة القادمة", "sunrise": "الشروق", "jumua": "الجمعة", "ayahTitle": "آية اليوم",
        "tasbihTitle": "تسبيح اليوم", "weekTitle": "هذا الأسبوع", "mashallah": "ما شاء الله!",
        "relight": "أشعل شعلتك من جديد", "readAyah": "اقرأ آية اليوم",
        "unlockCta": "افتح مع Premium", "refreshCta": "افتح Nour",
        "refreshOtherTitle": "هذه الأداة تحتاج إلى تحديث",
      ] : [
        "nextPrayer": "Next prayer", "sunrise": "Chourouk", "jumua": "Jumu'a",
        "ayahTitle": "Ayah of the day", "tasbihTitle": "Tasbih of the day", "weekTitle": "This week",
        "mashallah": "Mashallah!", "relight": "Relight your flame", "readAyah": "Read today's ayah",
        "unlockCta": "Unlock with Premium", "refreshCta": "Open Nour",
        "refreshOtherTitle": "This widget needs a refresh",
      ]
    func ayah(_ surah: Int, _ number: Int, _ name: String, _ arabic: String, _ translation: String)
      -> WidgetSnapshot.Ayah
    {
      .init(
        day: 0, surah: surah, ayah: number, reference: "\(name) · \u{2066}\(surah):\(number)\u{2069}",
        arabic: arabic, translation: rtl ? nil : translation, transliteration: rtl ? nil : "x",
        audioUrl: "https://cdn.islamic.network/1.mp3")
    }
    let url = Bundle(for: Self.self).url(forResource: "ayah_texts", withExtension: "json")!
    let verses = try! JSONDecoder().decode([AyahText].self, from: Data(contentsOf: url))
    let dhikrs = [
      ("سُبْحَانَ اللَّهِ", "SubhanAllah", 100, 32), ("الْحَمْدُ لِلَّهِ", "Alhamdulilah", 100, 100),
      ("اللَّهُ أَكْبَرُ", "Allahu Akbar", 100, 33), ("لَا إِلَٰهَ إِلَّا اللَّهُ", "La ilaha illallah", 33, 0),
    ]
    return WidgetSnapshot(
      v: 1, locale: rtl ? "ar" : "en", rtl: rtl,
      strings: .init(
        texts: texts,
        dayLetters: rtl ? ["ن", "ث", "ر", "خ", "ج", "س", "ح"] : ["M", "T", "W", "T", "F", "S", "S"],
        dayNames: []),
      premium: .init(active: true, accessUntil: nil, onExpiry: .refresh),
      prayers: slots.indices.map {
        .init(
          slot: slots[$0], name: names[$0], at: start + Int64($0) * 14_400_000, label: times[$0],
          iqama: 10, utcOffsetMin: 0, source: .mosque, day: "2026-12-24")
      },
      mosque: .init(name: rtl ? "مسجد النور" : "Annour Center Mulhouse", logoFile: nil),
      days: [
        .init(
          date: "2026-12-24", dateLabel: rtl ? "الأحد 18 صفر" : "Sun, 18 Safar", sunrise: "06:28",
          jumua: "14:00")
      ],
      ayahs: verses.map { ayah($0.surah, $0.ayah, rtl ? "سورة" : String($0.reference.prefix { $0 != "·" }).trimmingCharacters(in: .whitespaces), $0.arabic, $0.translation) },
      tasbih: .init(
        date: "2026-12-24", session: "s",
        items: dhikrs.enumerated().map {
          .init(
            id: $0.offset + 1, arabic: $0.element.0, name: $0.element.1, target: $0.element.2,
            ofLabel: rtl ? "من \($0.element.2)" : "of \($0.element.2)", count: $0.element.3)
        }, appliedBatches: []),
      streak: nil)
  }
}
