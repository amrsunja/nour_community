import Foundation

/// Streak on a given local date (§7.1). Same rules as `streak_week.dart` and
/// `StreakState.kt`, tested with the same cases (`streak_cases.json`).
struct StreakState: Equatable {
  enum DayState: String { case validated, missed, actual, upcoming }

  enum Artwork: String { case embers, flame, flames }

  /// First value drawn with a group of flames. Same constant on Android.
  static let longStreak = 30

  let days: Int
  /// Monday → Sunday.
  let week: [DayState]

  var artwork: Artwork {
    days == 0 ? .embers : days < Self.longStreak ? .flame : .flames
  }

  init(days: Int, lastCounted: LocalDay?, today: LocalDay) {
    // One day ahead after travelling west: treated as today.
    let last = lastCounted.map { min($0, today) }
    if let last, days > 0, today.number - last.number <= 1 {
      self.days = days
    } else {
      self.days = 0
    }

    let todayIndex = today.weekdayIndex
    week = (0..<7).map { index in
      if index > todayIndex { return .upcoming }
      let day = today.number - todayIndex + index
      if let last, days > 0, day <= last.number, last.number - day < days { return .validated }
      return index == todayIndex ? .actual : .missed
    }
  }

  init(_ streak: WidgetSnapshot.Streak, today: LocalDay) {
    self.init(days: streak.days, lastCounted: LocalDay(streak.lastCounted), today: today)
  }
}
