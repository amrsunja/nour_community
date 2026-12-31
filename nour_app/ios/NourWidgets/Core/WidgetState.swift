import Foundation

/// What a widget shows at a given instant.
enum WidgetState: Equatable {
  case prayer(WidgetSnapshot.Prayer)
  case locked
  case refresh

  /// State resolution (§4.4). `android/.../widgets/WidgetState.kt` implements
  /// the same rules; both are tested with
  /// `test/fixtures/home_widgets/state_cases.json`.
  static func resolve(
    _ snapshot: WidgetSnapshot?,
    at now: Date,
    requiresPremium: Bool,
    timeZone: TimeZone = .current
  ) -> WidgetState {
    guard let snapshot else { return .refresh }

    if requiresPremium {
      switch WidgetAccess.resolve(snapshot, at: now) {
      case .open: break
      case .locked: return .locked
      case .refresh: return .refresh
      }
    }

    guard let next = snapshot.prayers.first(where: { $0.date > now }) else { return .refresh }

    // The device moved to another timezone: the computed location is outdated.
    if next.source == .computed,
      timeZone.secondsFromGMT(for: next.date) != next.utcOffsetMin * 60
    {
      return .refresh
    }
    return .prayer(next)
  }
}
