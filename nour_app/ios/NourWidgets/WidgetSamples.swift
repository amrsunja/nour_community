import Foundation

/// Sample data of the widget gallery, in the device's language.
private func text(_ key: String) -> String {
  NSLocalizedString("widget_sample_\(key)", bundle: .nourWidgets, comment: "")
}

extension PrayerDay {
  static func sample(at now: Date) -> PrayerDay {
    let rows: [(WidgetSnapshot.Prayer.Slot, String)] = [
      (.fajr, "05:03"), (.dhuhr, "13:54"), (.asr, "17:54"), (.maghrib, "21:10"), (.isha, "22:30"),
    ]
    let prayers = rows.map { slot, label in
      WidgetSnapshot.Prayer(
        slot: slot, name: text(slot.rawValue),
        at: Int64((now.timeIntervalSince1970 + 22 * 60 + 12) * 1000), label: label, iqama: 10,
        utcOffsetMin: 0, source: .computed)
    }
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .islamicUmmAlQura)
    formatter.setLocalizedDateFormatFromTemplate("EEEdMMMM")
    return PrayerDay(
      next: prayers[3], prayers: prayers,
      day: .init(
        date: "", dateLabel: formatter.string(from: now), sunrise: "06:28", jumua: "14:00"),
      mosque: nil)
  }
}

extension AyahContent {
  static var sample: AyahContent {
    // Blank in Arabic, where no translation is shown.
    let translation = text("ayah_text").trimmingCharacters(in: .whitespaces)
    return AyahContent(
      ayah: .init(
        day: 0, surah: 94, ayah: 6,
        reference: text("ayah_reference"),
        arabic: "إِنَّ مَعَ الْعُسْرِ يُسْرًا",
        translation: translation.isEmpty ? nil : translation, transliteration: nil,
        audioUrl: "https://cdn.islamic.network/sample.mp3"),
      audio: .idle, showsTransliteration: false)
  }
}

extension TasbihState {
  static var sample: TasbihState {
    let texts = [
      ("سُبْحَانَ اللَّهِ", 16), ("الْحَمْدُ لِلَّهِ", 33), ("اللَّهُ أَكْبَرُ", 11),
    ]
    let items = texts.enumerated().map { index, item in
      WidgetSnapshot.Tasbih.Item(
        id: index, arabic: item.0, name: text("dhikr_\(index + 1)"), target: 33,
        ofLabel: text("of_33"), count: item.1)
    }
    let today = LocalDay(Date())
    return TasbihState(
      .init(date: today.text, session: "", items: items, appliedBatches: []),
      taps: .init(), today: today)!
  }
}

extension StreakContent {
  static var sample: StreakContent {
    let today = LocalDay(Date())
    let label = text("streak")
    return StreakContent(
      .init(days: 22, lastCounted: today.text, label: label, labelZero: label), today: today)
  }
}
