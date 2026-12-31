import SwiftUI
import WidgetKit

struct PremiumEntry<Value>: TimelineEntry {
  let date: Date
  let snapshot: WidgetSnapshot?
  let state: WidgetContent<Value>
}

/// Timeline of the ayah, tasbih and streak widgets, from the stored snapshot.
struct PremiumProvider<Value>: TimelineProvider {
  /// Instants at which the content changes by itself.
  let changes: (Date) -> [Date]
  let value: (WidgetSnapshot, Date) -> Value?
  let sample: () -> Value

  func placeholder(in context: Context) -> PremiumEntry<Value> {
    PremiumEntry(date: Date(), snapshot: nil, state: .content(sample()))
  }

  func getSnapshot(in context: Context, completion: @escaping (PremiumEntry<Value>) -> Void) {
    let now = Date()
    let entry = entry(.load(), at: now)
    // The gallery shows a sample, never a lock (§2).
    if context.isPreview {
      if case .content = entry.state { return completion(entry) }
      return completion(placeholder(in: context))
    }
    completion(entry)
  }

  func getTimeline(
    in context: Context, completion: @escaping (Timeline<PremiumEntry<Value>>) -> Void
  ) {
    let now = Date()
    let snapshot = WidgetSnapshot.load()
    completion(
      Timeline(
        entries: WidgetDates.timeline(snapshot, from: now, changes: changes(now))
          .map { entry(snapshot, at: $0) },
        policy: .after(now.addingTimeInterval(PrayerTimeline.reloadInterval))))
  }

  func entry(_ snapshot: WidgetSnapshot?, at date: Date) -> PremiumEntry<Value> {
    PremiumEntry(
      date: date, snapshot: snapshot,
      state: WidgetContent(snapshot, at: date) { value($0, date) })
  }
}

// MARK: Ayah of the day

extension AyahContent {
  /// Verse of the UTC day, like the daily verse of the app.
  init?(_ snapshot: WidgetSnapshot, at date: Date) {
    let day = LocalDay.utcDay(of: date)
    guard let ayah = snapshot.ayahs.first(where: { $0.day == day }) else { return nil }
    self.init(
      ayah: ayah, audio: AyahAudioState.load().at(date, day: day),
      showsTransliteration: AyahTextChoice.showsTransliteration)
  }
}

struct AyahWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(
      kind: WidgetKind.ayah.rawValue,
      provider: PremiumProvider(
        // The play button also comes back by itself.
        changes: { WidgetDates.utcMidnights(after: $0) + [AyahAudioState.load().until].compactMap { $0 } },
        value: AyahContent.init(_:at:), sample: { .sample })
    ) {
      AyahWidgetView(entry: $0)
    }
    .configurationDisplayName("widget_ayah_title")
    .description("widget_ayah_description")
    .supportedFamilies([.systemMedium, .systemLarge])
    .contentMarginsDisabled()
  }
}

struct AyahWidgetView: View {
  let entry: PremiumEntry<AyahContent>
  @Environment(\.widgetFamily) private var family

  var body: some View { Self.make(entry, WidgetSize(family)) }

  static func make(_ entry: PremiumEntry<AyahContent>, _ size: WidgetSize)
    -> PremiumWidgetView<AyahContent, AyahWidgetContent>
  {
    PremiumWidgetView(
      kind: .ayah, snapshot: entry.snapshot, state: entry.state, url: { _ in WidgetLinks.ayah }
    ) { AyahWidgetContent(content: $0, texts: $1, size: size) }
  }
}

// MARK: Tasbih of the day

struct TasbihWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(
      kind: WidgetKind.tasbih.rawValue,
      provider: PremiumProvider(
        changes: { WidgetDates.midnights(after: $0) },
        value: { snapshot, date in
          snapshot.tasbih.flatMap {
            TasbihState($0, taps: TapStore.shared?.read() ?? .init(), today: LocalDay(date))
          }
        },
        sample: { .sample })
    ) {
      TasbihWidgetView(entry: $0)
    }
    .configurationDisplayName("widget_tasbih_title")
    .description("widget_tasbih_description")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    .contentMarginsDisabled()
  }
}

struct TasbihWidgetView: View {
  let entry: PremiumEntry<TasbihState>
  @Environment(\.widgetFamily) private var family

  var body: some View { Self.make(entry, WidgetSize(family)) }

  static func make(_ entry: PremiumEntry<TasbihState>, _ size: WidgetSize)
    -> PremiumWidgetView<TasbihState, TasbihWidgetContent>
  {
    PremiumWidgetView(
      kind: .tasbih, snapshot: entry.snapshot, state: entry.state,
      // "Open Nour" without a known dhikr: the app itself.
      url: { $0.map { WidgetLinks.dhikr($0.selected.item.id) } ?? WidgetLinks.streak }
    ) { TasbihWidgetContent(state: $0, texts: $1, size: size) }
  }
}

// MARK: Streak

struct StreakWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(
      kind: WidgetKind.streak.rawValue,
      provider: PremiumProvider(
        changes: { WidgetDates.midnights(after: $0) },
        value: { snapshot, date in
          snapshot.streak.map { StreakContent($0, today: LocalDay(date)) }
        },
        sample: { .sample })
    ) {
      StreakWidgetView(entry: $0)
    }
    .configurationDisplayName("widget_streak_title")
    .description("widget_streak_description")
    .supportedFamilies([.systemSmall, .systemMedium])
    .contentMarginsDisabled()
  }
}

struct StreakWidgetView: View {
  let entry: PremiumEntry<StreakContent>
  @Environment(\.widgetFamily) private var family

  var body: some View { Self.make(entry, WidgetSize(family)) }

  static func make(_ entry: PremiumEntry<StreakContent>, _ size: WidgetSize)
    -> PremiumWidgetView<StreakContent, StreakWidgetContent>
  {
    PremiumWidgetView(
      kind: .streak, snapshot: entry.snapshot, state: entry.state, url: { _ in WidgetLinks.streak }
    ) { StreakWidgetContent(content: $0, texts: $1, size: size) }
  }
}
