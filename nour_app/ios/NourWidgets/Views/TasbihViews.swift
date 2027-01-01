import SwiftUI
import WidgetKit

/// A bead of the tasbih: gold with a light centre, or almost dark.
private struct Bead: View {
  let lit: Bool
  let side: CGFloat

  var body: some View {
    Circle()
      .fill(
        lit
          ? RadialGradient(
            colors: [Color(red: 1, green: 0.93, blue: 0.76), WidgetTokens.textYellow, WidgetTokens.gold],
            center: .center, startRadius: 0, endRadius: side / 2)
          : RadialGradient(
            colors: [WidgetTokens.beadOff, WidgetTokens.beadOff], center: .center, startRadius: 0,
            endRadius: side / 2)
      )
      .frame(width: side, height: side)
      .shadow(color: lit ? WidgetTokens.textYellow.opacity(0.45) : .clear, radius: side * 0.18)
  }
}

/// Starts at the top and turns clockwise, in every language.
private struct BeadRing<Center: View>: View {
  let row: TasbihState.Row
  let side: CGFloat
  @ViewBuilder let center: Center

  var body: some View {
    let count = row.beadCount
    // Beads almost touch; a short target keeps reasonable beads.
    let bead = min(side * 0.092, .pi * side / CGFloat(max(count, 1)) * 0.86)
    ZStack {
      ForEach(0..<count, id: \.self) { index in
        let angle = Double(index) / Double(count) * 2 * .pi
        Bead(lit: index < row.litBeads, side: bead)
          .offset(
            x: sin(angle) * (side - bead) / 2,
            y: -cos(angle) * (side - bead) / 2)
      }
      center.padding(side * 0.16)
    }
    .frame(width: side, height: side)
    .environment(\.layoutDirection, .leftToRight)
  }
}

/// Follows the reading direction.
private struct BeadLine: View {
  let row: TasbihState.Row

  var body: some View {
    GeometryReader { geometry in
      let count = max(row.beadCount, 1)
      let step = geometry.size.width / CGFloat(count)
      let bead = min(step * 0.96, geometry.size.height)
      HStack(spacing: 0) {
        ForEach(0..<count, id: \.self) { index in
          Bead(lit: index < row.litBeads, side: bead).frame(width: step)
        }
      }
      .frame(height: geometry.size.height)
    }
  }
}

/// One dot per dhikr, a longer one for the current dhikr.
private struct DhikrDots: View {
  let state: TasbihState
  let scale: MockupScale

  var body: some View {
    HStack(spacing: scale(4)) {
      ForEach(state.rows.indices, id: \.self) { index in
        Capsule()
          .fill(index == state.selectedIndex ? WidgetTokens.gold : WidgetTokens.beadOff)
          .frame(width: scale(index == state.selectedIndex ? 16 : 8), height: scale(8))
      }
    }
  }
}

private struct CountText: View {
  let row: TasbihState.Row
  let count: CGFloat
  let label: CGFloat
  let scale: MockupScale

  var body: some View {
    VStack(spacing: 0) {
      Text(String(row.round))
        .font(scale.font(count, .medium))
        .monospacedDigit()
        .foregroundColor(.white)
        .widgetAccentable()
      Text(row.item.ofLabel).font(scale.font(label)).foregroundColor(WidgetTokens.textYellow)
    }
    .lineLimit(1)
    .minimumScaleFactor(0.6)
  }
}

struct TasbihWidgetContent: View {
  let state: TasbihState
  let texts: WidgetTexts
  let size: WidgetSize

  private var row: TasbihState.Row { state.selected }

  var body: some View {
    switch size {
    case .small: small
    case .medium: medium
    case .large: large
    }
  }

  private var small: some View {
    MockupLayout(height: 217) { scale, _ in
      VStack(spacing: 0) {
        Text(texts.tasbihTitle).font(scale.font(16)).foregroundColor(WidgetTokens.textParagraph)
        Spacer(minLength: scale(6))
        addButton {
          BeadRing(row: row, side: scale(112)) {
            CountText(row: row, count: 34, label: 12, scale: scale)
          }
        }
        Spacer(minLength: scale(6))
        name(scale)
      }
      .lineLimit(1)
      .minimumScaleFactor(0.6)
      .padding(.horizontal, scale(16))
      .padding(.top, scale(18))
      .padding(.bottom, scale(22))
    }
  }

  private var medium: some View {
    MockupLayout(height: 211) { scale, _ in
      VStack(spacing: 0) {
        WidgetHeader(title: texts.tasbihTitle, scale: scale) {
          (Text(String(row.round)).font(scale.font(16, .semibold)).foregroundColor(.white)
            + Text(verbatim: " ")
            + Text(row.item.ofLabel).foregroundColor(WidgetTokens.textYellow))
            .monospacedDigit()
            .layoutPriority(1)
        }
        Spacer(minLength: 0)
        arabic(scale, 30)
        name(scale)
        Spacer(minLength: 0)
        addButton {
          BeadLine(row: row).frame(height: scale(13)).padding(.vertical, scale(13))
            .contentShape(Rectangle())
        }
        nextButton(scale)
      }
      .padding(.horizontal, scale(27))
      .padding(.top, scale(20))
      .padding(.bottom, scale(10))
    }
  }

  private var large: some View {
    MockupLayout(height: 453) { scale, _ in
      VStack(spacing: 0) {
        WidgetHeader(title: texts.tasbihTitle, scale: scale) { EmptyView() }
        arabic(scale, 30)
        name(scale)
        Spacer(minLength: 0)
        addButton {
          BeadRing(row: row, side: scale(136)) {
            CountText(row: row, count: 40, label: 14, scale: scale)
          }
        }
        Spacer(minLength: 0)
        nextButton(scale)
        VStack(spacing: scale(10)) {
          ForEach(Array(state.visible), id: \.item.id) { progress($0, scale) }
        }
      }
      .padding(.horizontal, scale(20))
      .padding(.top, scale(20))
      .padding(.bottom, scale(26))
    }
  }

  private func arabic(_ scale: MockupScale, _ size: CGFloat) -> some View {
    ArabicLine(text: row.item.arabic, size: scale(size), width: scale(360))
      .foregroundColor(.white)
      .accessibilityHidden(true)
  }

  private func name(_ scale: MockupScale) -> some View {
    Text(row.item.name)
      .font(scale.font(16.5, .medium))
      .foregroundColor(WidgetTokens.textYellow)
      .lineLimit(1)
      .minimumScaleFactor(0.6)
      .accessibilityHidden(true)
  }

  private func progress(_ row: TasbihState.Row, _ scale: MockupScale) -> some View {
    VStack(spacing: scale(5)) {
      HStack {
        Text(row.item.name)
          .foregroundColor(row.completed ? .white : WidgetTokens.textYellow)
        Spacer(minLength: scale(8))
        Text(verbatim: "\(min(row.total, row.item.target)) / \(row.item.target)")
          .monospacedDigit()
          .foregroundColor(WidgetTokens.textParagraph)
          .environment(\.layoutDirection, .leftToRight)
          .layoutPriority(1)
      }
      .font(scale.font(15.5))
      .lineLimit(1)
      .minimumScaleFactor(0.7)
      GeometryReader { geometry in
        ZStack(alignment: .leading) {
          Capsule().fill(Color.white.opacity(0.3))
          Capsule()
            .fill(row.completed ? WidgetTokens.pastelGreen : WidgetTokens.gold)
            .frame(width: geometry.size.width * row.progress)
        }
      }
      .frame(height: scale(8))
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(row.item.name), \(min(row.total, row.item.target)) / \(row.item.target)")
  }

  /// The ring or the line is one button; around it, a tap opens the dhikr.
  @ViewBuilder
  private func addButton<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
    let spoken = "\(row.item.name), \(row.round) \(row.item.ofLabel), \(texts.addOne)"
    if #available(iOS 17.0, *) {
      Button(intent: AddDhikrIntent()) { label().contentShape(Rectangle()) }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
    } else {
      label()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
  }

  @ViewBuilder
  private func nextButton(_ scale: MockupScale) -> some View {
    let dots = DhikrDots(state: state, scale: scale)
      .frame(width: scale(150), height: scale(32))
      .contentShape(Rectangle())
    if state.rows.count > 1, #available(iOS 17.0, *) {
      Button(intent: NextDhikrIntent()) { dots }
        .buttonStyle(.plain)
        .accessibilityLabel(texts.nextDhikr)
    } else {
      dots.accessibilityHidden(true)
    }
  }
}
