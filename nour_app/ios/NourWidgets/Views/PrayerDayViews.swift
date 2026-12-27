import SwiftUI
import WidgetKit

/// `05:03 +10`, always left to right.
private struct PrayerTime: View {
  let prayer: WidgetSnapshot.Prayer
  let size: CGFloat
  let iqamaSize: CGFloat
  let scale: MockupScale
  var weight: Font.Weight = .medium
  var color: Color = .white
  /// Keeps the times of a list aligned when only some have an iqama.
  var iqamaWidth: CGFloat?

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: scale(7)) {
      Text(prayer.label).font(scale.font(size, weight)).foregroundColor(color).layoutPriority(1)
      if prayer.iqama > 0 || iqamaWidth != nil {
        Text(prayer.iqama > 0 ? "+\(String(prayer.iqama))" : "")
          .font(scale.font(iqamaSize, .medium))
          .foregroundColor(color.opacity(0.5))
          .frame(width: iqamaWidth, alignment: .trailing)
      }
    }
    .monospacedDigit()
    .environment(\.layoutDirection, .leftToRight)
  }
}

/// Next prayer and the five prayers of its day (§5.3).
struct PrayerMediumView: View {
  let day: PrayerDay
  let texts: WidgetTexts

  var body: some View {
    MockupLayout(height: 211) { scale, _ in
      VStack(spacing: 0) {
        VStack(spacing: scale(11)) {
          WidgetHeader(title: texts.nextPrayer, scale: scale) {
            Text(day.mosque?.name ?? "").foregroundColor(WidgetTokens.textParagraph)
          }
          HStack(alignment: .firstTextBaseline, spacing: scale(12)) {
            Text(day.next.name)
              .font(scale.font(32, .medium))
              .foregroundColor(.white)
              .widgetAccentable()
            Spacer(minLength: 0)
            PrayerTime(prayer: day.next, size: 31, iqamaSize: 16, scale: scale)
              .layoutPriority(1)
          }
        }
        .padding(.horizontal, scale(14))
        Spacer(minLength: 0)
        HStack(spacing: scale(4)) {
          ForEach(day.prayers, id: \.slot) { prayer in
            chip(prayer, scale)
          }
        }
      }
      .lineLimit(1)
      .minimumScaleFactor(0.6)
      .padding(.horizontal, scale(14))
      .padding(.top, scale(20))
      .padding(.bottom, scale(18))
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(day.spoken(texts))
  }

  private func chip(_ prayer: WidgetSnapshot.Prayer, _ scale: MockupScale) -> some View {
    let isNext = prayer.slot == day.next.slot
    return VStack(alignment: .leading, spacing: scale(3)) {
      Text(prayer.name).font(scale.font(13)).foregroundColor(.white.opacity(isNext ? 1 : 0.8))
      Text(prayer.label)
        .font(scale.font(17, .medium))
        .monospacedDigit()
        .foregroundColor(.white)
        .environment(\.layoutDirection, .leftToRight)
    }
    .padding(.horizontal, scale(9))
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .background {
      if isNext {
        FullColorImage(name: "prayer_\(prayer.slot.rawValue)")
          .scaledToFill()
          .overlay(Color.black.opacity(0.4))
          .environment(\.layoutDirection, .leftToRight)
      } else {
        Color.white.opacity(0.06)
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: scale(8), style: .continuous))
    .frame(height: scale(54))
  }
}

/// Mosque, next prayer, the whole day, sunrise and Jumu'a (§5.4).
struct PrayerLargeView: View {
  let day: PrayerDay
  let texts: WidgetTexts
  /// Start of the countdown (date of the timeline entry).
  let from: Date

  var body: some View {
    MockupLayout(height: 453) { scale, _ in
      VStack(spacing: 0) {
        header(scale).frame(height: scale(32))
        Spacer(minLength: 0)
        VStack(spacing: scale(3)) {
          Text(texts.nextPrayer)
            .font(scale.font(15))
            .foregroundColor(WidgetTokens.textParagraph)
          Text(day.next.name)
            .font(scale.font(30, .medium))
            .foregroundColor(.white)
            .widgetAccentable()
          PrayerTime(prayer: day.next, size: 30, iqamaSize: 15, scale: scale)
        }
        Spacer(minLength: 0)
        VStack(spacing: scale(2)) {
          ForEach(day.prayers, id: \.slot) { row($0, scale) }
        }
        Spacer(minLength: 0)
        footer(scale).padding(.horizontal, scale(10))
      }
      .lineLimit(1)
      .minimumScaleFactor(0.6)
      .padding(.horizontal, scale(26))
      .padding(.vertical, scale(20))
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(day.spoken(texts))
  }

  private func header(_ scale: MockupScale) -> some View {
    HStack(spacing: scale(10)) {
      if let mosque = day.mosque {
        MosqueLogo(file: mosque.logoFile, side: scale(30))
        Text(mosque.name)
      }
      Spacer(minLength: scale(8))
      Text(day.day?.dateLabel ?? "").layoutPriority(1)
    }
    .font(scale.font(15.5))
    .foregroundColor(WidgetTokens.textParagraph)
  }

  private func row(_ prayer: WidgetSnapshot.Prayer, _ scale: MockupScale) -> some View {
    let isNext = prayer.slot == day.next.slot
    let color = isNext ? WidgetTokens.textYellow : .white
    return HStack(spacing: scale(8)) {
      Text(prayer.name).font(scale.font(17.5, .medium)).foregroundColor(color)
      Spacer(minLength: 0)
      PrayerTime(
        prayer: prayer, size: 17.5, iqamaSize: 16, scale: scale, color: color,
        iqamaWidth: day.prayers.contains { $0.iqama > 0 } ? scale(30) : nil
      )
      .layoutPriority(1)
    }
    .overlay {
      if isNext {
        Text(timerInterval: from...max(from, prayer.date), countsDown: true)
          .font(scale.font(15, .medium))
          .monospacedDigit()
          .foregroundColor(WidgetTokens.textYellow)
          .multilineTextAlignment(.center)
          .frame(width: scale(90))
          .environment(\.layoutDirection, .leftToRight)
          .environment(\.locale, Locale(identifier: "en_US_POSIX"))
      }
    }
    .padding(.horizontal, scale(10))
    .frame(height: scale(36))
    .background {
      if isNext {
        RoundedRectangle(cornerRadius: scale(5), style: .continuous).fill(WidgetTokens.goldRow)
      }
    }
  }

  @ViewBuilder
  private func footer(_ scale: MockupScale) -> some View {
    HStack {
      if let sunrise = day.day?.sunrise { time(texts.sunrise, sunrise) }
      Spacer(minLength: scale(8))
      if let jumua = day.day?.jumua { time(texts.jumua, jumua) }
    }
    .font(scale.font(15.5))
    .foregroundColor(WidgetTokens.textParagraph)
  }

  /// Isolates keep `06:28` in order inside an Arabic or Urdu line.
  private func time(_ name: String, _ time: String) -> some View {
    Text("\(name) \u{2066}\(time)\u{2069}").monospacedDigit()
  }
}

/// Logo stored by the app, or a neutral symbol.
private struct MosqueLogo: View {
  let file: String?
  let side: CGFloat

  var body: some View {
    Group {
      if let image {
        Image(uiImage: image).resizable().scaledToFill()
      } else {
        Color.white.opacity(0.08).overlay(
          Image(systemName: "moon.stars.fill")
            .resizable()
            .scaledToFit()
            .foregroundColor(WidgetTokens.textYellow)
            .padding(side * 0.24))
      }
    }
    .frame(width: side, height: side)
    .clipShape(RoundedRectangle(cornerRadius: side * 0.18, style: .continuous))
  }

  private var image: UIImage? {
    guard let file, let folder = WidgetSnapshot.sharedFolder else { return nil }
    return UIImage(contentsOfFile: folder.appendingPathComponent(file).path)
  }
}

extension PrayerDay {
  func spoken(_ texts: WidgetTexts) -> String {
    ([texts.nextPrayer, next.name, next.label] + prayers.map { "\($0.name) \($0.label)" })
      .joined(separator: ", ")
  }
}
