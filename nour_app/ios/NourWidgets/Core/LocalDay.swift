import Foundation

/// A calendar date without time: streaks and tasbih counts belong to a date,
/// so instants and daylight-saving changes never matter.
struct LocalDay: Equatable, Comparable {
  /// Days since 1970-01-01.
  let number: Int

  private static let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
  }()

  private static func calendar(_ timeZone: TimeZone) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return calendar
  }

  init(number: Int) { self.number = number }

  /// `YYYY-MM-DD`
  init?(_ text: String?) {
    let parts = (text ?? "").split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3,
      let date = Self.utc.date(
        from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    else { return nil }
    number = Self.utcDay(of: date)
  }

  init(_ date: Date, in timeZone: TimeZone = .current) {
    let parts = Self.calendar(timeZone).dateComponents([.year, .month, .day], from: date)
    number = Self.utcDay(of: Self.utc.date(from: parts)!)
  }

  /// Whole UTC days since 1970-01-01, like the daily verse of the app.
  static func utcDay(of date: Date) -> Int { Int(floor(date.timeIntervalSince1970 / 86400)) }

  var text: String {
    let date = Date(timeIntervalSince1970: TimeInterval(number) * 86400)
    let parts = Self.utc.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
  }

  /// 0 = Monday. 1970-01-01 was a Thursday.
  var weekdayIndex: Int { (((number + 3) % 7) + 7) % 7 }

  static func < (a: LocalDay, b: LocalDay) -> Bool { a.number < b.number }
}

/// Instants at which a Premium widget changes by itself (§4.3).
enum WidgetDates {
  static let window: TimeInterval = 72 * 3600

  /// Local midnights, from calendar dates: a day can last 23 or 25 hours.
  static func midnights(after now: Date, timeZone: TimeZone = .current) -> [Date] {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let start = calendar.startOfDay(for: now)
    return (1...3).compactMap { offset in
      calendar.date(byAdding: .day, value: offset, to: start).map(calendar.startOfDay(for:))
    }
  }

  static func utcMidnights(after now: Date) -> [Date] {
    let today = LocalDay.utcDay(of: now)
    return (1...3).map { Date(timeIntervalSince1970: TimeInterval(today + $0) * 86400) }
  }

  /// Now, then `changes` and the end of Premium within 72 hours.
  static func timeline(
    _ snapshot: WidgetSnapshot?, from now: Date, changes: [Date]
  ) -> [Date] {
    let end = now.addingTimeInterval(window)
    let all = Set(changes + [snapshot?.premium?.accessUntilDate].compactMap { $0 })
    return [now] + all.filter { $0 > now && $0 <= end }.sorted()
  }
}
