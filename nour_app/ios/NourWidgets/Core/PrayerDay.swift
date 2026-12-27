import Foundation

/// Content of the medium and large prayer widgets: the next prayer and the
/// whole day it belongs to. After Isha that is tomorrow, so the highlighted
/// row is always in the list (§5.2).
struct PrayerDay: Equatable {
  let next: WidgetSnapshot.Prayer
  /// The five prayers, in order.
  let prayers: [WidgetSnapshot.Prayer]
  let day: WidgetSnapshot.Day?
  /// Nil when the times are computed: they are not the mosque's.
  let mosque: WidgetSnapshot.Mosque?

  /// Nil when fewer than five prayers are known that day → "Open Nour".
  static func resolve(_ snapshot: WidgetSnapshot, next: WidgetSnapshot.Prayer) -> PrayerDay? {
    guard let date = next.day else { return nil }
    let prayers = snapshot.prayers.filter { $0.day == date }
    guard prayers.count == 5, Set(prayers.map(\.slot)).count == 5 else { return nil }
    return PrayerDay(
      next: next,
      prayers: prayers,
      day: snapshot.days.first { $0.date == date },
      mosque: next.source == .mosque ? snapshot.mosque : nil)
  }
}
