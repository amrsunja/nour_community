import Foundation

enum WidgetKind: String, CaseIterable {
  /// Raw values are the WidgetKit kinds, also in `HomeWidgetKind` (Dart).
  case prayer = "NourPrayerWidget"
  case ayah = "NourAyahWidget"
  case tasbih = "NourTasbihWidget"
  case streak = "NourStreakWidget"
}

enum WidgetSize { case small, medium, large }

/// Premium gate (base guide §4.3): the app reduced the server status to dates,
/// native code only compares them.
enum WidgetAccess: Equatable {
  case open, locked, refresh

  /// Everything is Premium except the small prayer widget. The only place that
  /// knows it on iOS.
  static func requiresPremium(_ kind: WidgetKind, _ size: WidgetSize) -> Bool {
    !(kind == .prayer && size == .small)
  }

  /// Checked before anything else, so a locked widget shows no personal data.
  static func resolve(_ snapshot: WidgetSnapshot?, at now: Date) -> WidgetAccess {
    guard let premium = snapshot?.premium else { return .refresh }
    if !premium.active { return .locked }
    if let end = premium.accessUntilDate, end <= now {
      return premium.onExpiry == .locked ? .locked : .refresh
    }
    return .open
  }
}

/// Content of a Premium widget, or one of the two state views.
enum WidgetContent<Value> {
  case content(Value)
  case locked
  case refresh

  init(_ snapshot: WidgetSnapshot?, at now: Date, _ value: (WidgetSnapshot) -> Value?) {
    switch WidgetAccess.resolve(snapshot, at: now) {
    case .locked: self = .locked
    case .refresh: self = .refresh
    case .open:
      if let snapshot, let value = value(snapshot) {
        self = .content(value)
      } else {
        self = .refresh
      }
    }
  }
}
