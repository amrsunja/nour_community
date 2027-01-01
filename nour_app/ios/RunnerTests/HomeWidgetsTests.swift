import SwiftUI
import WidgetKit
import XCTest

/// The widget sources are compiled into this target. State cases are shared
/// with Android (`test/fixtures/home_widgets/state_cases.json`).
final class HomeWidgetsTests: XCTestCase {
  private struct Case: Decodable {
    let name: String
    let snapshot: String?
    let now: Int64
    let timezone: String
    let requiresPremium: Bool
    let expected: String
    let slot: String?
  }

  private func cases() throws -> [Case] {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "state_cases", withExtension: "json"))
    return try JSONDecoder().decode([Case].self, from: Data(contentsOf: url))
  }

  func testStateResolution() throws {
    let cases = try cases()
    XCTAssertFalse(cases.isEmpty)
    for c in cases {
      let state = WidgetState.resolve(
        .decode(c.snapshot),
        at: Date(epochMilliseconds: c.now),
        requiresPremium: c.requiresPremium,
        timeZone: try XCTUnwrap(TimeZone(identifier: c.timezone)))
      switch state {
      case .prayer(let prayer):
        XCTAssertEqual(c.expected, "prayer", c.name)
        XCTAssertEqual(c.slot, prayer.slot.rawValue, c.name)
      case .locked: XCTAssertEqual(c.expected, "locked", c.name)
      case .refresh: XCTAssertEqual(c.expected, "refresh", c.name)
      }
    }
  }

  private func snapshot(hours: [Double], from now: Date, accessUntil: Date? = nil) -> WidgetSnapshot {
    WidgetSnapshot(
      v: 1, locale: "en", rtl: false,
      strings: .init(),
      premium: .init(
        active: true, accessUntil: accessUntil.map { Int64($0.timeIntervalSince1970 * 1000) },
        onExpiry: .locked),
      prayers: hours.map {
        .init(
          slot: .asr, name: "", at: Int64((now.timeIntervalSince1970 + $0 * 3600) * 1000),
          label: "", iqama: 0, utcOffsetMin: 0, source: .mosque)
      })
  }

  func testTimelineCoversTheNext72Hours() {
    let now = Date(timeIntervalSince1970: 1_798_000_000)
    let s = snapshot(hours: [-2, 1, 5, 71, 72, 73], from: now)
    XCTAssertEqual(
      PrayerTimeline.dates(for: s, from: now, requiresPremium: false),
      [0, 1, 5, 71, 72].map { now.addingTimeInterval($0 * 3600) })
  }

  func testTimelineEndsWithRefreshWhenTheScheduleEnds() throws {
    let now = Date(timeIntervalSince1970: 1_798_000_000)
    let s = snapshot(hours: [1, 5], from: now)
    let last = try XCTUnwrap(PrayerTimeline.dates(for: s, from: now, requiresPremium: false).last)
    XCTAssertEqual(WidgetState.resolve(s, at: last, requiresPremium: false), .refresh)
  }

  func testTimelineAddsTheEndOfAccessForPremiumSizesOnly() {
    let now = Date(timeIntervalSince1970: 1_798_000_000)
    let end = now.addingTimeInterval(2 * 3600)
    let s = snapshot(hours: [1, 5], from: now, accessUntil: end)
    XCTAssertTrue(PrayerTimeline.dates(for: s, from: now, requiresPremium: true).contains(end))
    XCTAssertFalse(PrayerTimeline.dates(for: s, from: now, requiresPremium: false).contains(end))
    XCTAssertEqual(WidgetState.resolve(s, at: end, requiresPremium: true), .locked)
  }

  func testTimelineWithoutSnapshot() {
    let now = Date()
    XCTAssertEqual(PrayerTimeline.dates(for: nil, from: now, requiresPremium: false), [now])
  }

  /// Nothing written yet: the widget speaks the device's language.
  func testFallbackTextsExistInEveryLanguage() throws {
    for language in ["ar", "bn", "de", "en", "fr", "id", "ms", "nl", "ru", "tr", "ur"] {
      let path = try XCTUnwrap(
        Bundle.nourWidgets.path(forResource: language, ofType: "lproj"), language)
      let strings = try XCTUnwrap(Bundle(path: path))
      for key in [
        "widget_next_prayer", "widget_refresh_title", "widget_refresh_cta", "widget_unlock_title",
        "widget_unlock_cta", "widget_sunrise", "widget_jumua", "widget_ayah_title", "widget_read_ayah",
        "widget_tasbih_title", "widget_streak_title", "widget_week_title", "widget_mashallah",
        "widget_relight", "widget_add_one", "widget_next_dhikr", "widget_play_ayah",
        "widget_pause_ayah", "widget_audio_unavailable", "widget_show_translation",
        "widget_show_transliteration", "widget_refresh_other_title", "widget_day_done",
        "widget_day_missed", "widget_day_today", "widget_day_upcoming", "widget_ayah_description",
        "widget_tasbih_description", "widget_streak_description", "widget_sample_fajr",
        "widget_sample_ayah_reference", "widget_sample_dhikr_1", "widget_sample_of_33",
        "widget_sample_streak",
      ] {
        XCTAssertNotEqual(
          strings.localizedString(forKey: key, value: key, table: nil), key, "\(language) \(key)")
      }
    }
  }

  /// Renders every view (attached to the test report) and checks that the
  /// artwork, crown and texts are really in the bundle.
  @MainActor
  func testRenderViews() throws {
    var entries: [(String, PrayerEntry)] = [
      ("locked", .init(date: Date(), state: .locked, snapshot: nil)),
      ("refresh", .init(date: Date(), state: .refresh, snapshot: nil)),
    ]
    for slot in PrayerWidgetPreviews.slots {
      XCTAssertNotNil(UIImage(named: "prayer_\(slot.rawValue)", in: .nourWidgets, with: nil))
      entries.append((slot.rawValue, PrayerWidgetPreviews.entry(slot)))
    }
    XCTAssertNotNil(UIImage(named: "premium_crown", in: .nourWidgets, with: nil))

    let rtl = WidgetSnapshot(
      v: 1, locale: "ar", rtl: true,
      strings: .init(texts: [
        "nextPrayer": "الصلاة القادمة", "unlockTitle": "أوقات الصلاة في لمحة",
        "unlockCta": "افتح مع Premium", "refreshTitle": "أوقات صلاتك تحتاج إلى تحديث",
        "refreshCta": "افتح Nour",
      ]),
      premium: nil, prayers: [])
    let maghrib = WidgetSnapshot.Prayer(
      slot: .maghrib, name: "المغرب", at: Int64((Date().timeIntervalSince1970 + 4332) * 1000),
      label: "21:10", iqama: 10, utcOffsetMin: 0, source: .computed)
    entries += [
      ("rtl_prayer", .init(date: Date(), state: .prayer(maghrib), snapshot: rtl)),
      ("rtl_locked", .init(date: Date(), state: .locked, snapshot: rtl)),
      ("rtl_refresh", .init(date: Date(), state: .refresh, snapshot: rtl)),
    ]

    for (name, entry) in entries {
      let widget = PrayerWidgetView(entry: entry, size: .small)
      let texts = WidgetTexts(snapshot: entry.snapshot)
      let view = ZStack {
        widget.background
        widget.content(texts)
      }
      .environment(\.layoutDirection, texts.layoutDirection ?? .leftToRight)
      .frame(width: 158, height: 158)
      .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
      let renderer = ImageRenderer(content: view)
      renderer.scale = 3
      let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
      attachment.name = "widget_\(name)"
      attachment.lifetime = .keepAlways
      add(attachment)
    }
  }
}
