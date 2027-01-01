import Foundation

/// Streak on a given local date (§7.1). Same rules as `streak_week.dart` and
/// `StreakState.kt`, tested with the same cases (`streak_cases.json`).
struct StreakState: Equatable {
  enum DayState: String { case validated, interrupted, missed, actual, upcoming }

  enum Artwork: String { case embers, flame, flames }

  /// First value drawn with a group of flames. Same constant on Android.
  static let longStreak = 30

  let days: Int
  /// Monday → Sunday.
  let week: [DayState]

  var artwork: Artwork {
    days == 0 ? .embers : days < Self.longStreak ? .flame : .flames
  }

  /// `completed`: completed days, also those outside the run.
  init(days: Int, lastCounted: LocalDay?, completed: [LocalDay] = [], today: LocalDay) {
    // One day ahead after travelling west: treated as today.
    let last = lastCounted.map { min($0, today) }
    if let last, days > 0, today.number - last.number <= 1 {
      self.days = days
    } else {
      self.days = 0
    }

    let numbers = Set(completed.map(\.number))
    func isCompleted(_ day: Int) -> Bool {
      if numbers.contains(day) { return true }
      guard let last, days > 0 else { return false }
      return day <= last.number && last.number - day < days
    }

    let todayIndex = today.weekdayIndex
    week = (0..<7).map { index in
      if index > todayIndex { return .upcoming }
      let day = today.number - todayIndex + index
      guard isCompleted(day) else { return index == todayIndex ? .actual : .missed }
      // Today doesn't count as skipped before it is over.
      return day + 1 < today.number && !isCompleted(day + 1) ? .interrupted : .validated
    }
  }

  init(_ streak: WidgetSnapshot.Streak, today: LocalDay) {
    self.init(
      days: streak.days, lastCounted: LocalDay(streak.lastCounted),
      completed: (streak.completed ?? []).compactMap { LocalDay($0) }, today: today)
  }
}
