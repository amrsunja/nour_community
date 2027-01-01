import SwiftUI
import WidgetKit

struct StreakContent {
  let state: StreakState
  let label: String

  init(_ streak: WidgetSnapshot.Streak, today: LocalDay) {
    state = StreakState(streak, today: today)
    label = state.days == 0 ? streak.labelZero : streak.label
  }
}

struct StreakWidgetContent: View {
  let content: StreakContent
  let texts: WidgetTexts
  let size: WidgetSize

  private var state: StreakState { content.state }
  private var title: String {
    if state.days == 0 { return texts.relight }
    return size == .small ? texts.mashallah : texts.weekTitle
  }

  var body: some View {
    if size == .small { small } else { medium }
  }

  private var small: some View {
    MockupLayout(height: 217) { scale, _ in
      VStack(alignment: .leading, spacing: 0) {
        Text(title).font(scale.font(16)).foregroundColor(WidgetTokens.textParagraph)
          .minimumScaleFactor(0.6)
        // Without a streak the number leaves its place to the smoke.
        if state.days == 0 { Spacer(minLength: 0) }
        number(scale, 50)
        Spacer(minLength: 0).frame(maxHeight: state.days == 0 ? 0 : .infinity)
      }
      .padding(.horizontal, scale(21))
      .padding(.top, scale(20))
      .padding(.bottom, scale(20))
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background { artwork(scale) }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(title), \(state.days) \(content.label)")
  }

  private var medium: some View {
    MockupLayout(height: 211) { scale, _ in
      VStack(alignment: .leading, spacing: 0) {
        Text(title).font(scale.font(16)).foregroundColor(WidgetTokens.textParagraph)
        number(scale, 46)
        Spacer(minLength: 0)
        week(scale)
      }
      .padding(.horizontal, scale(27))
      .padding(.top, scale(18))
      .padding(.bottom, scale(21))
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background { artwork(scale) }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      (["\(title), \(state.days) \(content.label)"]
        + zip(dayNames, state.week).map { "\($0), \(texts.day($1))" }).joined(separator: ". "))
  }

  private func number(_ scale: MockupScale, _ size: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(String(state.days))
        .font(scale.font(size, .bold))
        .foregroundColor(WidgetTokens.textYellow)
        .widgetAccentable()
      Text(content.label)
        .font(scale.font(16, .semibold))
        .foregroundColor(WidgetTokens.textYellow)
    }
    .lineLimit(1)
    .minimumScaleFactor(0.6)
  }

  /// Position of the artwork on the mockups, cut by the corner. In Arabic and
  /// Urdu it moves to the other corner but keeps its shape.
  @ViewBuilder
  private func artwork(_ scale: MockupScale) -> some View {
    let (name, box, trailing, bottom): (String, CGSize, CGFloat, CGFloat) = {
      switch (size, state.artwork) {
      case (.small, .embers): return ("streak_embers", CGSize(width: 73, height: 166), 14, 6)
      case (.small, .flame): return ("streak_flame", CGSize(width: 172, height: 224), -48, -58)
      case (.small, .flames): return ("streak_flames", CGSize(width: 205, height: 190), -34, -40)
      case (_, .embers): return ("streak_embers", CGSize(width: 49, height: 112), 46, 90)
      default: return ("streak_flames", CGSize(width: 252, height: 234), -50, -44)
      }
    }()
    Color.clear.overlay(alignment: .bottomTrailing) {
      FullColorImage(name: name)
        .frame(width: scale(box.width), height: scale(box.height))
        .environment(\.layoutDirection, .leftToRight)
        .padding(.trailing, scale(trailing))
        .padding(.bottom, scale(bottom))
    }
  }

  private var dayNames: [String] {
    texts.snapshot?.strings.dayNames ?? []
  }

  private var dayLetters: [String] {
    if let letters = texts.snapshot?.strings.dayLetters, letters.count == 7 { return letters }
    // Gallery before the first start: letters of the device's language.
    let calendar = Calendar.current
    let symbols = calendar.veryShortStandaloneWeekdaySymbols
    return (0..<7).map { symbols[($0 + 1) % 7] }
  }

  private func week(_ scale: MockupScale) -> some View {
    HStack(spacing: 0) {
      ForEach(Array(zip(dayLetters, state.week).enumerated()), id: \.offset) { _, day in
        DayCircle(letter: day.0, state: day.1, scale: scale).frame(maxWidth: .infinity)
      }
    }
    .padding(.horizontal, scale(10))
    .frame(height: scale(66))
    .background {
      RoundedRectangle(cornerRadius: scale(16), style: .continuous)
        .fill(WidgetTokens.bgPrimary.opacity(0.92))
        .overlay(
          RoundedRectangle(cornerRadius: scale(16), style: .continuous)
            .strokeBorder(Color.white.opacity(0.3), lineWidth: 1))
    }
  }
}

/// `UIStreakDay`: a filled day, or an outline only.
private struct DayCircle: View {
  let letter: String
  let state: StreakState.DayState
  let scale: MockupScale

  @Environment(\.widgetRenderingMode) private var renderingMode

  var body: some View {
    let color: Color = {
      switch state {
      case .validated: return WidgetTokens.dayValidated
      case .interrupted: return WidgetTokens.gold
      case .actual: return .white
      case .missed: return WidgetTokens.dayMissed
      case .upcoming: return .white.opacity(0.3)
      }
    }()
    let filled = state != .missed && state != .upcoming
    // One colour (tinted, StandBy at night): a full circle would hide the
    // letter, so filled days are translucent.
    let fill = renderingMode == .fullColor ? color : color.opacity(0.35)
    ZStack {
      Circle().strokeBorder(color, lineWidth: 1)
      if filled { Circle().fill(fill).padding(scale(5)) }
      Text(letter)
        .font(scale.font(17, .semibold))
        .foregroundColor(state == .actual && renderingMode == .fullColor ? .black : .white)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .padding(.horizontal, scale(4))
    }
    .frame(width: scale(42), height: scale(42))
  }
}
