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

/// The same column in every size: centred and not stretched in the large
/// ones, icon beside the text in the wide one.
private struct StateLayout<Icon: View, CtaView: View>: View {
  let title: String
  @ViewBuilder let icon: Icon
  @ViewBuilder let button: CtaView

  var body: some View {
    GeometryReader { geometry in
      let size = geometry.size
      if size.width > size.height * 1.5 {
        wide(size)
      } else {
        // Large: the small layout in the centre, a little bigger.
        let side = min(min(size.width, size.height), 210)
        column(side)
          .frame(width: side, height: side)
          .frame(width: size.width, height: size.height)
      }
    }
  }

  private func wide(_ size: CGSize) -> some View {
    let side = size.height
    return HStack(spacing: side * 0.14) {
      icon.frame(width: side * 0.3, height: side * 0.3)
      VStack(alignment: .leading, spacing: side * 0.1) {
        Text(title)
          .font(.system(size: side * 0.105, weight: .medium))
          .foregroundColor(.white)
          .lineLimit(3)
          .minimumScaleFactor(0.75)
        button
          .font(.system(size: side * 0.085, weight: .semibold))
          .lineLimit(1)
          .minimumScaleFactor(0.65)
          .frame(maxWidth: side * 1.15)
      }
    }
    .padding(.horizontal, side * 0.15)
    .frame(width: size.width, height: size.height)
  }

  private func column(_ side: CGFloat) -> some View {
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
