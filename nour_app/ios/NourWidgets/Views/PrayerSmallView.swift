import SwiftUI
import WidgetKit

/// Next prayer, small size (§8.1). Sizes are fractions of the widget side,
/// measured on the mockups, so every device keeps the same proportions.
struct PrayerSmallView: View {
  let prayer: WidgetSnapshot.Prayer
  let caption: String
  /// Start of the countdown (date of the timeline entry).
  let from: Date

  @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

  var body: some View {
    GeometryReader { geometry in
      let side = min(geometry.size.width, geometry.size.height)
      // Follows the text size setting as far as the layout allows.
      let unit = side * min(max(textScale, 0.9), 1.15)

      VStack(spacing: 0) {
        Text(caption)
          .font(.system(size: unit * 0.077))
          .foregroundColor(.white.opacity(0.75))
          .padding(.top, side * 0.1)
        Spacer(minLength: 0)
        Text(prayer.name)
          .font(.system(size: unit * 0.155, weight: .medium))
          .foregroundColor(.white)
          .modifier(Accentable())
        HStack(alignment: .firstTextBaseline, spacing: side * 0.045) {
          Text(prayer.label)
            .font(.system(size: unit * 0.085, weight: .medium))
            .foregroundColor(.white)
            .layoutPriority(1)
          if prayer.iqama > 0 {
            Text("+\(String(prayer.iqama))")
              .font(.system(size: unit * 0.075, weight: .medium))
              .foregroundColor(.white.opacity(0.55))
          }
        }
        .monospacedDigit()
        .environment(\.layoutDirection, .leftToRight)
        .padding(.top, side * 0.015)
        // The name sits slightly above the centre.
        .padding(.bottom, side * 0.05)
        Spacer(minLength: 0)
        Text(timerInterval: from...max(from, prayer.date), countsDown: true)
          .font(.system(size: unit * 0.08, weight: .medium))
          .monospacedDigit()
          .foregroundColor(.white)
          .multilineTextAlignment(.center)
          .environment(\.layoutDirection, .leftToRight)
          // Western digits, like the prayer time above.
          .environment(\.locale, Locale(identifier: "en_US_POSIX"))
          .padding(.bottom, side * 0.1)
      }
      .lineLimit(1)
      .minimumScaleFactor(0.6)
      .padding(.horizontal, side * 0.07)
      .frame(width: geometry.size.width, height: geometry.size.height)
      .shadow(color: .black.opacity(0.25), radius: 2, y: 0.5)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(caption), \(prayer.name), \(prayer.label)")
  }
}

/// Artwork of the prayer under the dark overlay.
struct PrayerArtworkBackground: View {
  let slot: WidgetSnapshot.Prayer.Slot

  var body: some View {
    WidgetTokens.bgSurface
      .overlay(
        Image("prayer_\(slot.rawValue)", bundle: .nourWidgets)
          .resizable()
          .scaledToFill()
      )
      .overlay(WidgetTokens.artworkOverlay)
      .clipped()
      // The artwork is a landscape, never mirrored.
      .environment(\.layoutDirection, .leftToRight)
  }
}

/// Tinted Home Screens: the prayer name takes the user's accent colour.
private struct Accentable: ViewModifier {
  func body(content: Content) -> some View { content.widgetAccentable() }
}
