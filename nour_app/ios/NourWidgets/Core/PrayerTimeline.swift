import Foundation

/// Instants at which the prayer widget changes (§6.2).
enum PrayerTimeline {
  static let window: TimeInterval = 72 * 3600
  static let reloadInterval: TimeInterval = 24 * 3600

  /// Now, then every prayer of the next 72 hours (each entry shows the prayer
  /// that follows it; the last known prayer leads to "Open Nour"), plus the
  /// end of access for Premium sizes.
  static func dates(for snapshot: WidgetSnapshot?, from now: Date, requiresPremium: Bool) -> [Date] {
    let end = now.addingTimeInterval(window)
    var dates = Set(snapshot?.prayers.map(\.date) ?? [])
    if requiresPremium, let accessUntil = snapshot?.premium?.accessUntilDate {
      dates.insert(accessUntil)
    }
    return [now] + dates.filter { $0 > now && $0 <= end }.sorted()
  }
}
