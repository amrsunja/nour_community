import SwiftUI
import WidgetKit

/// Texts of a widget: the app's language when a snapshot exists, otherwise
/// the device's (nothing written yet, just after installation).
struct WidgetTexts {
  let snapshot: WidgetSnapshot?

  /// `name` is a `WidgetText` of the app, `fallback` a key of the catalog.
  private func text(_ name: String, _ fallback: String) -> String {
    if let text = snapshot?.strings.texts[name], !text.isEmpty { return text }
    return NSLocalizedString(fallback, bundle: .nourWidgets, comment: "")
  }

  var nextPrayer: String { text("nextPrayer", "widget_next_prayer") }
  var sunrise: String { text("sunrise", "widget_sunrise") }
  var jumua: String { text("jumua", "widget_jumua") }
  var ayahTitle: String { text("ayahTitle", "widget_ayah_title") }
  var readAyah: String { text("readAyah", "widget_read_ayah") }
  var tasbihTitle: String { text("tasbihTitle", "widget_tasbih_title") }
  var streakTitle: String { text("streakTitle", "widget_streak_title") }
  var weekTitle: String { text("weekTitle", "widget_week_title") }
  var mashallah: String { text("mashallah", "widget_mashallah") }
  var relight: String { text("relight", "widget_relight") }
  var addOne: String { text("addOne", "widget_add_one") }
  var nextDhikr: String { text("nextDhikr", "widget_next_dhikr") }
  var playAyah: String { text("playAyah", "widget_play_ayah") }
  var pauseAyah: String { text("pauseAyah", "widget_pause_ayah") }
  var audioUnavailable: String { text("audioUnavailable", "widget_audio_unavailable") }
  var showTranslation: String { text("showTranslation", "widget_show_translation") }
  var showTransliteration: String { text("showTransliteration", "widget_show_transliteration") }
  var unlockCta: String { text("unlockCta", "widget_unlock_cta") }
  var refreshCta: String { text("refreshCta", "widget_refresh_cta") }

  /// What the locked widget is about.
  func unlockTitle(_ kind: WidgetKind) -> String {
    switch kind {
    case .prayer: return text("unlockTitle", "widget_unlock_title")
    case .ayah: return ayahTitle
    case .tasbih: return tasbihTitle
    case .streak: return streakTitle
    }
  }

  func refreshTitle(_ kind: WidgetKind) -> String {
    kind == .prayer
      ? text("refreshTitle", "widget_refresh_title")
      : text("refreshOtherTitle", "widget_refresh_other_title")
  }

  func day(_ state: StreakState.DayState) -> String {
    switch state {
    case .validated, .interrupted: return text("dayDone", "widget_day_done")
    case .missed: return text("dayMissed", "widget_day_missed")
    case .actual: return text("dayToday", "widget_day_today")
    case .upcoming: return text("dayUpcoming", "widget_day_upcoming")
    }
  }

  /// Nour has its own language setting: never the device's direction when the
  /// snapshot says otherwise.
  var layoutDirection: LayoutDirection? { snapshot.map { $0.rtl ? .rightToLeft : .leftToRight } }
}

/// Draws a state and links it to the app (§5.6).
struct PrayerWidgetView: View {
  let entry: PrayerEntry
  let size: WidgetSize

  var body: some View {
    let texts = WidgetTexts(snapshot: entry.snapshot)
    WidgetScaffold(texts: texts, url: url) {
      content(texts)
    } background: {
      background
    }
  }

  @ViewBuilder
  func content(_ texts: WidgetTexts) -> some View {
    switch entry.state {
    case .prayer(let prayer):
      switch size {
      case .small: PrayerSmallView(prayer: prayer, caption: texts.nextPrayer, from: entry.date)
      case .medium:
        if let day = entry.day { PrayerMediumView(day: day, texts: texts) }
      case .large:
        if let day = entry.day { PrayerLargeView(day: day, texts: texts, from: entry.date) }
      }
    case .locked:
      LockedView(title: texts.unlockTitle(.prayer), cta: texts.unlockCta)
    case .refresh:
      RefreshView(title: texts.refreshTitle(.prayer), cta: texts.refreshCta)
    }
  }

  @ViewBuilder
  var background: some View {
    switch entry.state {
    case .prayer(let prayer):
      if size == .small { PrayerArtworkBackground(slot: prayer.slot) } else { PremiumBackground() }
    case .locked: LockedBackground()
    case .refresh: RefreshBackground()
    }
  }

  private var url: URL? {
    if case .locked = entry.state { return WidgetLinks.premium }
    return WidgetLinks.prayer
  }
}

enum WidgetLinks {
  private static let host = "https://nour-community.com"

  static let prayer = URL(string: "\(host)/widget/prayer")
  static let ayah = URL(string: "\(host)/daily-ayah")
  static let streak = URL(string: "\(host)/widget/streak")
  static let premium = URL(string: "\(host)/premium?ctx=widget")
  static func dhikr(_ id: Int) -> URL? { URL(string: "\(host)/dhikr/\(id)") }
}

/// Direction, background and tap target of every widget.
struct WidgetScaffold<Content: View, Background: View>: View {
  let texts: WidgetTexts
  let url: URL?
  @ViewBuilder let content: Content
  @ViewBuilder let background: Background

  @Environment(\.layoutDirection) private var deviceDirection

  var body: some View {
    content
      .environment(\.layoutDirection, texts.layoutDirection ?? deviceDirection)
      .modifier(ContainerBackground { background })
      .widgetURL(url)
  }
}

/// Content, lock or "Open Nour" of the ayah, tasbih and streak widgets.
struct PremiumWidgetView<Value, Content: View>: View {
  let kind: WidgetKind
  let snapshot: WidgetSnapshot?
  let state: WidgetContent<Value>
  let url: (Value?) -> URL?
  @ViewBuilder let content: (Value, WidgetTexts) -> Content

  var body: some View {
    WidgetScaffold(texts: texts, url: link) { inner } background: { background }
  }

  var texts: WidgetTexts { WidgetTexts(snapshot: snapshot) }

  @ViewBuilder
  var inner: some View {
    switch state {
    case .content(let value): content(value, texts)
    case .locked: LockedView(title: texts.unlockTitle(kind), cta: texts.unlockCta)
    case .refresh: RefreshView(title: texts.refreshTitle(kind), cta: texts.refreshCta)
    }
  }

  @ViewBuilder
  var background: some View {
    switch state {
    case .content: PremiumBackground()
    case .locked: LockedBackground()
    case .refresh: RefreshBackground()
    }
  }

  private var link: URL? {
    switch state {
    case .content(let value): return url(value)
    case .locked: return WidgetLinks.premium
    case .refresh: return url(nil)
    }
  }
}

/// `containerBackground` lets iOS 17+ remove the artwork (StandBy, tinted and
/// clear Home Screens); iOS 16 has a plain background.
private struct ContainerBackground<Background: View>: ViewModifier {
  @ViewBuilder let background: Background

  func body(content: Content) -> some View {
    if #available(iOS 17.0, *) {
      content.containerBackground(for: .widget) { background }
    } else {
      content.background(background)
    }
  }
}

private final class BundleToken {}

extension Bundle {
  /// Bundle holding the widget resources (also when compiled into the tests).
  static let nourWidgets = Bundle(for: BundleToken.self)
}
