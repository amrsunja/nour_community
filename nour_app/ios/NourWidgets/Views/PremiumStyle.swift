import SwiftUI
import WidgetKit

/// Green gradient and pattern of the Premium widgets (§8).
struct PremiumBackground: View {
  var body: some View {
    WidgetTokens.premiumBackground
      .overlay(alignment: .top) {
        Image("premium_pattern", bundle: .nourWidgets)
          .resizable()
          .scaledToFill()
          .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
          .opacity(0.5)
      }
      .clipped()
  }
}

/// Distances measured on the mockups, in their pixels, turned into points.
/// Text also follows the text size setting, as far as the layout allows.
struct MockupScale {
  let ratio: CGFloat
  let textRatio: CGFloat

  init(height: CGFloat, mockup: CGFloat, textScale: CGFloat) {
    ratio = height / mockup
    textRatio = ratio * min(max(textScale, 0.9), 1.15)
  }

  func callAsFunction(_ pixels: CGFloat) -> CGFloat { pixels * ratio }

  func font(_ pixels: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    .system(size: pixels * textRatio, weight: weight)
  }
}

/// Gives the scale of a widget to its layout.
struct MockupLayout<Content: View>: View {
  let height: CGFloat
  @ViewBuilder let content: (MockupScale, CGSize) -> Content

  @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

  var body: some View {
    GeometryReader { geometry in
      content(
        MockupScale(height: geometry.size.height, mockup: height, textScale: textScale),
        geometry.size
      )
      .frame(width: geometry.size.width, height: geometry.size.height)
    }
  }
}

/// The font of the Quran in the app.
enum ArabicFont {
  private static let name = "AmiriQuran-Regular"

  private static let registered: Void = {
    if let url = Bundle.nourWidgets.url(forResource: name, withExtension: "ttf") {
      CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
  }()

  static func uiFont(_ size: CGFloat) -> UIFont? {
    _ = registered
    return UIFont(name: name, size: size)
  }

  static func font(_ size: CGFloat) -> Font {
    uiFont(size).map { Font($0 as CTFont) } ?? .system(size: size)
  }
}

/// Wrapped Quran text. The font keeps a lot of room for its marks (2.45 times
/// the size), more than the mockups, and SwiftUI can't tighten the lines of a
/// `Text`: each line is its own.
struct ArabicText: View {
  /// Line height, in font sizes. Pause marks (U+06D6–U+06DC) sit above the
  /// letters and need more room, or they would touch the line above.
  static func linePitch(_ text: String) -> CGFloat {
    text.unicodeScalars.contains { (0x06D6...0x06DC).contains($0.value) } ? 2.2 : 1.8
  }

  let text: String
  let size: CGFloat
  let width: CGFloat

  var body: some View {
    let font = ArabicFont.font(size)
    VStack(spacing: 0) {
      ForEach(Array(Self.lines(text, size, width).enumerated()), id: \.offset) { _, line in
        Text(line)
          .font(font)
          .lineLimit(1)
          .minimumScaleFactor(0.9)
          .fixedSize(horizontal: false, vertical: true)
          .frame(height: size * Self.linePitch(text))
      }
    }
    .environment(\.layoutDirection, .rightToLeft)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(text)
  }

  static func height(_ text: String, _ size: CGFloat, _ width: CGFloat) -> CGFloat {
    CGFloat(lines(text, size, width).count) * size * linePitch(text)
  }

  static func lines(_ text: String, _ size: CGFloat, _ width: CGFloat) -> [String] {
    let font = ArabicFont.uiFont(size) ?? .systemFont(ofSize: size)
    let string = NSAttributedString(string: text, attributes: [.font: font])
    let typesetter = CTTypesetterCreateWithAttributedString(string)
    var lines: [String] = []
    var start = 0
    while start < string.length {
      // At least one character, so the loop always ends.
      let count = max(CTTypesetterSuggestLineBreak(typesetter, start, Double(width)), 1)
      let line = (text as NSString).substring(with: NSRange(location: start, length: count))
      lines.append(line.trimmingCharacters(in: .whitespaces))
      start += count
    }
    return lines
  }
}

/// One line of Quran font, smaller when it doesn't fit.
struct ArabicLine: View {
  let text: String
  let size: CGFloat
  let width: CGFloat

  var body: some View {
    let natural = (text as NSString).size(
      withAttributes: [.font: ArabicFont.uiFont(size) ?? .systemFont(ofSize: size)])
    Text(text)
      .font(ArabicFont.font(size * min(1, width / max(natural.width, 1))))
      .fixedSize()
      .frame(width: width, height: size * 1.75)
  }
}

/// Artwork that keeps its colours on tinted Home Screens (iOS 18).
struct FullColorImage: View {
  let name: String

  var body: some View {
    let image = Image(name, bundle: .nourWidgets).resizable()
    if #available(iOS 18.0, *) {
      image.widgetAccentedRenderingMode(.accentedDesaturated)
    } else {
      image
    }
  }
}

/// Title on one side, detail on the other.
struct WidgetHeader<Detail: View>: View {
  let title: String
  let scale: MockupScale
  @ViewBuilder let detail: Detail

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: scale(12)) {
      Text(title).foregroundColor(WidgetTokens.textParagraph)
      Spacer(minLength: 0)
      detail
    }
    .font(scale.font(16))
    .lineLimit(1)
    .minimumScaleFactor(0.7)
  }
}
