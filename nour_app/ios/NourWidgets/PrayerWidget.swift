import SwiftUI
import WidgetKit

struct PrayerEntry: TimelineEntry {
  let date: Date
  let state: WidgetState
  let snapshot: WidgetSnapshot?

  /// Gallery and placeholder: attractive sample data, never an empty state.
  static func sample(at now: Date = Date()) -> PrayerEntry {
    PrayerEntry(
      date: now,
      state: .prayer(
        .init(
          slot: .maghrib,
          name: NSLocalizedString("widget_sample_prayer", bundle: .nourWidgets, comment: ""),
          at: Int64((now.timeIntervalSince1970 + 22 * 60 + 12) * 1000),
          label: "21:10",
          iqama: 10,
          utcOffsetMin: 0,
          source: .computed
        )),
      snapshot: nil
    )
  }
}

/// Builds the timeline from the stored snapshot: no network, no location.
struct PrayerProvider: TimelineProvider {
  /// False for the small widget, which is free for everyone.
  let requiresPremium: Bool

  func placeholder(in context: Context) -> PrayerEntry { .sample() }

  func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
    let now = Date()
    let entry = entry(WidgetSnapshot.load(), at: now)
    if context.isPreview, case .prayer = entry.state {
      completion(entry)
    } else {
      completion(context.isPreview ? .sample(at: now) : entry)
    }
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
    let now = Date()
    let snapshot = WidgetSnapshot.load()
    let entries = PrayerTimeline
      .dates(for: snapshot, from: now, requiresPremium: requiresPremium)
      .map { entry(snapshot, at: $0) }
    completion(
      Timeline(
        entries: entries,
        policy: .after(now.addingTimeInterval(PrayerTimeline.reloadInterval))))
  }

  private func entry(_ snapshot: WidgetSnapshot?, at date: Date) -> PrayerEntry {
    PrayerEntry(
      date: date,
      state: .resolve(snapshot, at: date, requiresPremium: requiresPremium),
      snapshot: snapshot
    )
  }
}

/// Next prayer, small. Free: it never shows a lock or any Premium text.
struct PrayerSmallWidget: Widget {
  /// Also used by `HomeWidgetsLocalDatasource` to reload it.
  static let kind = "NourPrayerWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: Self.kind, provider: PrayerProvider(requiresPremium: false)) {
      PrayerWidgetView(entry: $0)
    }
    .configurationDisplayName("widget_next_prayer")
    .description("widget_prayer_description")
    .supportedFamilies([.systemSmall])
    .contentMarginsDisabled()
  }
}
