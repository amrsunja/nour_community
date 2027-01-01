import SwiftUI
import WidgetKit

/// One text layout of the verse, from the most complete to the smallest
/// (§5.5). The first one whose *measured* height fits is drawn; the text is
/// never cut, and a translation never appears without the Arabic.
struct AyahFit: Equatable {
  /// Points.
  let arabic: CGFloat
  /// Nil = Arabic alone.
  let translation: CGFloat?

  static let minArabic: CGFloat = 16
  static let minTranslation: CGFloat = 11

  /// Space between the two texts.
  static func gap(_ arabic: CGFloat) -> CGFloat { arabic * 0.2 }

  /// Nil: even the Arabic alone is too long → reference and "Read".
  static func resolve(
    arabic: String, translation: String?, in size: CGSize, maxArabic: CGFloat,
    maxTranslation: CGFloat
  ) -> AyahFit? {
    let steps = stride(from: 1.0, through: 0.0, by: -0.1)
    func between(_ low: CGFloat, _ high: CGFloat, _ step: Double) -> CGFloat {
      (max(low, high) - low) * CGFloat(step) + low
    }
    if let translation, !translation.isEmpty {
      for step in steps {
        let a = between(minArabic, maxArabic, step)
        let t = between(minTranslation, maxTranslation, step)
        let height =
          arabicHeight(arabic, a, size.width) + gap(a)
          + self.height(translation, translationFont(t), size.width)
        if height <= size.height { return AyahFit(arabic: a, translation: t) }
      }
    }
    for step in steps {
      let a = between(minArabic, maxArabic, step)
      if arabicHeight(arabic, a, size.width) <= size.height {
        return AyahFit(arabic: a, translation: nil)
      }
    }
    return nil
  }

  static func translationFont(_ size: CGFloat) -> UIFont { .systemFont(ofSize: size, weight: .medium) }

  static func arabicHeight(_ text: String, _ size: CGFloat, _ width: CGFloat) -> CGFloat {
    ArabicText.height(text, size, width)
  }

  /// A small margin on the width: SwiftUI may break a line slightly earlier.
  static func height(_ text: String, _ font: UIFont, _ width: CGFloat) -> CGFloat {
    let box = (text as NSString).boundingRect(
      with: CGSize(width: width * 0.98, height: .greatestFiniteMagnitude),
      options: [.usesLineFragmentOrigin, .usesFontLeading],
      attributes: [.font: font], context: nil)
    return ceil(box.height) + 1
  }
}

struct AyahContent {
  let ayah: WidgetSnapshot.Ayah
  let audio: AyahAudioState
  let showsTransliteration: Bool

  /// `Aa` is offered when both texts exist (none in Arabic).
  var hasChoice: Bool { ayah.translation != nil && ayah.transliteration != nil }

  /// Text under the Arabic, in the chosen version.
  var secondary: String? {
    hasChoice && showsTransliteration
      ? ayah.transliteration : ayah.translation.map { "“\($0)”" } ?? ayah.transliteration
  }
}

struct AyahWidgetContent: View {
  let content: AyahContent
  let texts: WidgetTexts
  let size: WidgetSize

  private var ayah: WidgetSnapshot.Ayah { content.ayah }

  var body: some View {
    let large = size == .large
    MockupLayout(height: large ? 453 : 211) { scale, _ in
      VStack(spacing: 0) {
        WidgetHeader(title: texts.ayahTitle, scale: scale) {
          Text(ayah.reference).foregroundColor(WidgetTokens.textYellow).layoutPriority(1)
        }
        .padding(.horizontal, scale(large ? 0 : 7))
        GeometryReader { box in
          verse(box.size, scale)
            .frame(width: box.size.width, height: box.size.height)
        }
        .padding(.vertical, scale(6))
        if large { buttons(scale).frame(height: scale(38)) }
      }
      .padding(.horizontal, scale(20))
      .padding(.vertical, scale(20))
    }
  }

  @ViewBuilder
  private func verse(_ box: CGSize, _ scale: MockupScale) -> some View {
    let large = size == .large
    let fit = AyahFit.resolve(
      arabic: ayah.arabic, translation: content.secondary, in: box,
      maxArabic: scale(large ? 35 : 43), maxTranslation: scale(large ? 20 : 18))
    if let fit {
      VStack(spacing: AyahFit.gap(fit.arabic)) {
        ArabicText(text: ayah.arabic, size: fit.arabic, width: box.width)
          .foregroundColor(.white)
          .widgetAccentable()
        if let size = fit.translation, let text = content.secondary {
          Text(text).font(Font(AyahFit.translationFont(size) as CTFont)).foregroundColor(.white)
        }
      }
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityElement(children: .combine)
    } else {
      VStack(spacing: scale(10)) {
        Text(ayah.reference).font(scale.font(28, .medium)).foregroundColor(WidgetTokens.textYellow)
        Text(texts.readAyah).font(scale.font(18, .medium)).foregroundColor(.white)
      }
      .lineLimit(2)
      .minimumScaleFactor(0.6)
      .multilineTextAlignment(.center)
      .accessibilityElement(children: .combine)
    }
  }

  /// Before iOS 17 a widget has no buttons: the whole widget opens the verse.
  private func buttons(_ scale: MockupScale) -> some View {
    HStack(spacing: scale(14)) {
      Spacer()
      if #available(iOS 17.0, *) {
        if content.hasChoice {
          Button(intent: ToggleAyahTextIntent()) {
            Text(verbatim: "Aa")
              .font(scale.font(23))
              .foregroundColor(.white)
              .frame(width: scale(56), height: scale(38))
              .contentShape(Rectangle())
          }
          .accessibilityLabel(
            content.showsTransliteration ? texts.showTranslation : texts.showTransliteration)
        }
        if AyahAudio.url(from: ayah.audioUrl) != nil {
          Button(intent: PlayAyahIntent()) { playButton(scale) }
            .accessibilityLabel(playLabel)
        }
      } else if AyahAudio.url(from: ayah.audioUrl) != nil {
        playButton(scale).accessibilityLabel(playLabel)
      }
    }
    .buttonStyle(.plain)
  }

  private var playLabel: String {
    switch content.audio {
    case .idle: return texts.playAyah
    case .playing: return texts.pauseAyah
    case .unavailable: return texts.audioUnavailable
    }
  }

  private func playButton(_ scale: MockupScale) -> some View {
    let (symbol, enabled): (String, Bool) = {
      switch content.audio {
      case .idle: return ("play.fill", true)
      case .playing: return ("pause.fill", true)
      case .unavailable: return ("speaker.slash.fill", false)
      }
    }()
    return Image(systemName: symbol)
      .font(.system(size: scale(18)))
      .foregroundColor(.white)
      .frame(width: scale(46), height: scale(38))
      .background(
        LinearGradient(colors: WidgetTokens.bgPriYellow, startPoint: .leading, endPoint: .trailing)
          .opacity(enabled ? 1 : 0.45)
          .clipShape(RoundedRectangle(cornerRadius: scale(11), style: .continuous)))
      // Never mirrored.
      .environment(\.layoutDirection, .leftToRight)
  }
}
