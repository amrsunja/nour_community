import SwiftUI
import WidgetKit

struct PrayerEntry: TimelineEntry {
  let date: Date
  let state: WidgetState
  let snapshot: WidgetSnapshot?
  /// The whole day, for the medium and large sizes.
  var day: PrayerDay?

  /// Gallery and placeholder: attractive sample data, never an empty state.
  static func sample(at now: Date = Date()) -> PrayerEntry {
    let day = PrayerDay.sample(at: now)
    return PrayerEntry(date: now, state: .prayer(day.next), snapshot: nil, day: day)
  }

  /// The medium and large sizes are Premium and need the whole day.
  static func resolve(_ snapshot: WidgetSnapshot?, at date: Date, size: WidgetSize) -> PrayerEntry {
    let state = WidgetState.resolve(
      snapshot, at: date, requiresPremium: WidgetAccess.requiresPremium(.prayer, size))
    guard size != .small, let snapshot, case .prayer(let next) = state else {
      return PrayerEntry(date: date, state: state, snapshot: snapshot)
    }
    let day = PrayerDay.resolve(snapshot, next: next)
    return PrayerEntry(
      date: date, state: day == nil ? .refresh : state, snapshot: snapshot, day: day)
  }
}

/// Builds the timeline from the stored snapshot: no network, no location.
struct PrayerProvider: TimelineProvider {
  func placeholder(in context: Context) -> PrayerEntry { .sample() }

  func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
    let now = Date()
    let entry = PrayerEntry.resolve(
      .load(), at: now, size: WidgetSize(context.family))
    if context.isPreview, case .prayer = entry.state {
      completion(entry)
    } else {
      completion(context.isPreview ? .sample(at: now) : entry)
    }
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
    let now = Date()
    let size = WidgetSize(context.family)
    let snapshot = WidgetSnapshot.load()
    let entries = PrayerTimeline
      .dates(
        for: snapshot, from: now, requiresPremium: WidgetAccess.requiresPremium(.prayer, size)
      )
      .map { PrayerEntry.resolve(snapshot, at: $0, size: size) }
    completion(
      Timeline(
        entries: entries,
        policy: .after(now.addingTimeInterval(PrayerTimeline.reloadInterval))))
  }
}

extension WidgetSize {
  init(_ family: WidgetFamily) {
    switch family {
    case .systemMedium: self = .medium
    case .systemLarge, .systemExtraLarge: self = .large
    default: self = .small
    }
  }
}

/// Next prayer. The small size is free and never shows a lock or any Premium
/// text; the medium and large ones are Premium.
struct PrayerWidget: Widget {
  /// Also used by `HomeWidgetsLocalDatasource` to reload it.
  static let kind = WidgetKind.prayer.rawValue

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: Self.kind, provider: PrayerProvider()) {
      SizedPrayerView(entry: $0)
    }
    .configurationDisplayName("widget_next_prayer")
    .description("widget_prayer_description")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    .contentMarginsDisabled()
  }
}

private struct SizedPrayerView: View {
  let entry: PrayerEntry
  @Environment(\.widgetFamily) private var family

  var body: some View { PrayerWidgetView(entry: entry, size: WidgetSize(family)) }
}
