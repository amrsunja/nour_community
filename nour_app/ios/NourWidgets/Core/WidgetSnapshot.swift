import Foundation

/// The JSON document written by the Flutter app
/// (docs/HOME_WIDGETS_IMPLEMENTATION.md §4.2). Flutter decides, native draws:
/// no prayer time, translation or access rule is computed here.
struct WidgetSnapshot: Equatable {
  static let version = 1
  static let appGroup = "group.com.nourcommunity.nour"
  static let storageKey = "nour_widgets_snapshot"

  /// Fixed texts, by the names of `WidgetText` in Dart. A missing one falls
  /// back to `Localizable.xcstrings` (`WidgetTexts`).
  struct Strings: Decodable, Equatable {
    var texts: [String: String] = [:]
    /// Monday → Sunday.
    var dayLetters: [String] = []
    var dayNames: [String] = []

    init(texts: [String: String] = [:], dayLetters: [String] = [], dayNames: [String] = []) {
      self.texts = texts
      self.dayLetters = dayLetters
      self.dayNames = dayNames
    }

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: Key.self)
      for key in container.allKeys {
        if let text = try? container.decode(String.self, forKey: key) {
          texts[key.stringValue] = text
        }
      }
      dayLetters = (try? container.decode([String].self, forKey: Key("dayLetters"))) ?? []
      dayNames = (try? container.decode([String].self, forKey: Key("dayNames"))) ?? []
    }

    private struct Key: CodingKey {
      let stringValue: String
      var intValue: Int? { nil }
      init(_ value: String) { stringValue = value }
      init?(stringValue: String) { self.stringValue = stringValue }
      init?(intValue: Int) { nil }
    }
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
    /// `YYYY-MM-DD` of the schedule day, linking the row to its `Day`. Nil in
    /// documents written before the Premium widgets.
    var day: String?

    var date: Date { Date(epochMilliseconds: at) }

    private enum CodingKeys: String, CodingKey {
      case slot, name, at, label, iqama, utcOffsetMin, source
      case day = "date"
    }
  }

  // Premium sections (docs/HOME_PREMIUM_WIDGETS_IMPLEMENTATION.md §4.2).

  struct Mosque: Decodable, Equatable {
    let name: String
    let logoFile: String?
  }

  struct Day: Decodable, Equatable {
    let date: String
    let dateLabel: String
    let sunrise: String?
    let jumua: String?
  }

  struct Ayah: Decodable, Equatable {
    /// Whole UTC days since 1970-01-01.
    let day: Int
    let surah: Int
    let ayah: Int
    let reference: String
    let arabic: String
    let translation: String?
    let transliteration: String?
    let audioUrl: String?
  }

  struct Tasbih: Decodable, Equatable {
    struct Item: Decodable, Equatable {
      let id: Int
      let arabic: String
      let name: String
      let target: Int
      let ofLabel: String
      let count: Int
    }

    let date: String
    let session: String
    let items: [Item]
    let appliedBatches: [String]
  }

  struct Streak: Decodable, Equatable {
    let days: Int
    let lastCounted: String?
    /// Completed days of the week. Nil in documents of older app versions.
    var completed: [String]?
    let label: String
    let labelZero: String
  }

  let v: Int
  let locale: String
  let rtl: Bool
  let strings: Strings
  /// Nil until the app got a first answer from the server.
  let premium: Premium?
  /// Sorted by `at`.
  let prayers: [Prayer]
  var mosque: Mosque?
  var days: [Day] = []
  var ayahs: [Ayah] = []
  var tasbih: Tasbih?
  var streak: Streak?

  /// Nil when missing, corrupt or written by another schema version.
  static func decode(_ json: String?) -> WidgetSnapshot? {
    guard let data = json?.data(using: .utf8),
      let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data),
      snapshot.v == version
    else { return nil }
    return snapshot
  }

  /// Files shared by the app and the extension.
  static var sharedFolder: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
      .appendingPathComponent("widgets", isDirectory: true)
  }

  static func load() -> WidgetSnapshot? {
    decode(UserDefaults(suiteName: appGroup)?.string(forKey: storageKey))
  }
}

extension WidgetSnapshot: Decodable {
  private enum CodingKeys: String, CodingKey {
    case v, locale, rtl, strings, premium, prayers, mosque, days, ayahs, tasbih, streak
  }

  /// In an extension, so the memberwise initialiser stays available. A missing
  /// or unreadable Premium section only affects the widget that needs it.
  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    v = try c.decode(Int.self, forKey: .v)
    locale = (try? c.decode(String.self, forKey: .locale)) ?? "en"
    rtl = (try? c.decode(Bool.self, forKey: .rtl)) ?? false
    strings = (try? c.decode(Strings.self, forKey: .strings)) ?? Strings()
    premium = try c.decodeIfPresent(Premium.self, forKey: .premium)
    prayers = try c.decode([Prayer].self, forKey: .prayers)
    mosque = try? c.decode(Mosque.self, forKey: .mosque)
    days = (try? c.decode([Day].self, forKey: .days)) ?? []
    ayahs = (try? c.decode([Ayah].self, forKey: .ayahs)) ?? []
    tasbih = try? c.decode(Tasbih.self, forKey: .tasbih)
    streak = try? c.decode(Streak.self, forKey: .streak)
  }
}

extension Date {
  init(epochMilliseconds: Int64) {
    self.init(timeIntervalSince1970: TimeInterval(epochMilliseconds) / 1000)
  }
}
