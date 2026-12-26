import SwiftUI
import WidgetKit

/// Premium size without Premium (§8.2). Never used by the free widget.
/// The whole widget is the tap target; the button is only drawn.
struct LockedView: View {
  let title: String
  let cta: String

  var body: some View {
    StateLayout(title: title) {
      Image("premium_crown", bundle: .nourWidgets).resizable().scaledToFit()
    } button: {
      Text(cta)
        .foregroundColor(.black)
        .modifier(CtaCapsule(background: LinearGradient(
          colors: WidgetTokens.bgPriYellow, startPoint: .leading, endPoint: .trailing)))
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(title). \(cta)")
  }
}

/// Data missing or out of date (§8.3). Shown to free and Premium users: calm,
/// no error, no Premium wording.
struct RefreshView: View {
  let title: String
  let cta: String

  var body: some View {
    StateLayout(title: title) {
      Image(systemName: "moon.stars.fill")
        .resizable()
        .scaledToFit()
        .foregroundColor(WidgetTokens.textYellow)
        .scaleEffect(0.8)
    } button: {
      Text(cta)
        .foregroundColor(WidgetTokens.textYellow)
        .modifier(CtaCapsule(background: WidgetTokens.textYellow.opacity(0.14)))
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(title). \(cta)")
  }
}

struct LockedBackground: View {
  var body: some View {
    LinearGradient(
      colors: WidgetTokens.bgPremiumBanner, startPoint: .topLeading, endPoint: .bottomTrailing)
  }
}

struct RefreshBackground: View {
  var body: some View {
    LinearGradient(
      colors: [WidgetTokens.bgSurface, WidgetTokens.bgPrimary], startPoint: .top, endPoint: .bottom)
  }
}

private struct StateLayout<Icon: View, CtaView: View>: View {
  let title: String
  @ViewBuilder let icon: Icon
  @ViewBuilder let button: CtaView

  var body: some View {
    GeometryReader { geometry in
      let side = min(geometry.size.width, geometry.size.height)
      VStack(spacing: 0) {
        icon.frame(width: side * 0.2, height: side * 0.2)
        Text(title)
          .font(.system(size: side * 0.09, weight: .medium))
          .foregroundColor(.white)
          .multilineTextAlignment(.center)
          .lineLimit(3)
          .minimumScaleFactor(0.75)
          .padding(.top, side * 0.06)
        Spacer(minLength: side * 0.05)
        button
          .font(.system(size: side * 0.076, weight: .semibold))
          .lineLimit(1)
          .minimumScaleFactor(0.65)
      }
      .padding(side * 0.1)
      .frame(width: geometry.size.width, height: geometry.size.height)
    }
  }
}

private struct CtaCapsule<Background: View>: ViewModifier {
  let background: Background

  func body(content: Content) -> some View {
    content
      .padding(.horizontal, 10)
      .padding(.vertical, 7)
      .frame(maxWidth: .infinity)
      .background(background.clipShape(Capsule()))
  }
}
