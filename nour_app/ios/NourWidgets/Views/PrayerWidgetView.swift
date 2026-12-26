import SwiftUI
import WidgetKit

/// Texts of a widget: the app's language when a snapshot exists, otherwise
/// the device's (nothing written yet, just after installation).
struct WidgetTexts {
  let snapshot: WidgetSnapshot?

  private func pick(_ text: String?, _ fallback: String) -> String {
    if let text, !text.isEmpty { return text }
    return NSLocalizedString(fallback, bundle: .nourWidgets, comment: "")
  }

  var nextPrayer: String { pick(snapshot?.strings.nextPrayer, "widget_next_prayer") }
  var unlockTitle: String { pick(snapshot?.strings.unlockTitle, "widget_unlock_title") }
  var unlockCta: String { pick(snapshot?.strings.unlockCta, "widget_unlock_cta") }
  var refreshTitle: String { pick(snapshot?.strings.refreshTitle, "widget_refresh_title") }
  var refreshCta: String { pick(snapshot?.strings.refreshCta, "widget_refresh_cta") }

  /// Nour has its own language setting: never the device's direction when the
  /// snapshot says otherwise.
  var layoutDirection: LayoutDirection? { snapshot.map { $0.rtl ? .rightToLeft : .leftToRight } }
}

/// Draws a state and links it to the app (§5.6).
struct PrayerWidgetView: View {
  let entry: PrayerEntry

  @Environment(\.layoutDirection) private var deviceDirection

  var body: some View {
    let texts = WidgetTexts(snapshot: entry.snapshot)
    content(texts)
      .environment(\.layoutDirection, texts.layoutDirection ?? deviceDirection)
      .modifier(ContainerBackground { background })
      .widgetURL(url)
  }

  @ViewBuilder
  func content(_ texts: WidgetTexts) -> some View {
    switch entry.state {
    case .prayer(let prayer):
      PrayerSmallView(prayer: prayer, caption: texts.nextPrayer, from: entry.date)
    case .locked:
      LockedView(title: texts.unlockTitle, cta: texts.unlockCta)
    case .refresh:
      RefreshView(title: texts.refreshTitle, cta: texts.refreshCta)
    }
  }

  @ViewBuilder
  var background: some View {
    switch entry.state {
    case .prayer(let prayer): PrayerArtworkBackground(slot: prayer.slot)
    case .locked: LockedBackground()
    case .refresh: RefreshBackground()
    }
  }

  private var url: URL? {
    switch entry.state {
    case .prayer, .refresh: return URL(string: "https://nour-community.com/widget/prayer")
    case .locked: return URL(string: "https://nour-community.com/premium?ctx=widget")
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
