import Foundation

/// The JSON document written by the Flutter app
/// (docs/HOME_WIDGETS_IMPLEMENTATION.md §4.2). Flutter decides, native draws:
/// no prayer time, translation or access rule is computed here.
struct WidgetSnapshot: Decodable, Equatable {
  static let version = 1
  static let appGroup = "group.com.nourcommunity.nour"
  static let storageKey = "nour_widgets_snapshot"

  struct Strings: Decodable, Equatable {
    let nextPrayer: String
    let unlockTitle: String
    let unlockCta: String
    let refreshTitle: String
    let refreshCta: String
  }

  struct Premium: Decodable, Equatable {
    enum ExpiryView: String, Decodable { case locked, refresh }

    let active: Bool
    /// Epoch milliseconds, nil = no end date.
    let accessUntil: Int64?
    let onExpiry: ExpiryView

    var accessUntilDate: Date? { accessUntil.map(Date.init(epochMilliseconds:)) }
  }

  struct Prayer: Decodable, Equatable {
    enum Slot: String, Decodable { case fajr, dhuhr, asr, maghrib, isha }
    enum Source: String, Decodable { case computed, mosque }

    let slot: Slot
    let name: String
    /// Epoch milliseconds.
    let at: Int64
    let label: String
    let iqama: Int
    let utcOffsetMin: Int
    let source: Source

    var date: Date { Date(epochMilliseconds: at) }
  }

  let v: Int
  let locale: String
  let rtl: Bool
  let strings: Strings
  /// Nil until the app got a first answer from the server.
  let premium: Premium?
  /// Sorted by `at`.
  let prayers: [Prayer]

  /// Nil when missing, corrupt or written by another schema version.
  static func decode(_ json: String?) -> WidgetSnapshot? {
    guard let data = json?.data(using: .utf8),
      let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data),
      snapshot.v == version
    else { return nil }
    return snapshot
  }

  static func load() -> WidgetSnapshot? {
    decode(UserDefaults(suiteName: appGroup)?.string(forKey: storageKey))
  }
}

extension Date {
  init(epochMilliseconds: Int64) {
    self.init(timeIntervalSince1970: TimeInterval(epochMilliseconds) / 1000)
  }
}
