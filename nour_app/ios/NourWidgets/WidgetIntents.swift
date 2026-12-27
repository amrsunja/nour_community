import AppIntents
import WidgetKit

// Buttons of the widgets (iOS 17+). Each one checks access again: a widget can
// still show its old content for a moment after Premium ended. Nothing here
// uses the network account of the user: taps are sent by the app (§6.4).

private func openSnapshot() -> WidgetSnapshot? {
  let snapshot = WidgetSnapshot.load()
  return WidgetAccess.resolve(snapshot, at: Date()) == .open ? snapshot : nil
}

/// +1 on the selected dhikr.
@available(iOS 17.0, *)
struct AddDhikrIntent: AppIntent {
  static let title: LocalizedStringResource = "widget_add_one"
  static let isDiscoverable = false

  func perform() async throws -> some IntentResult {
    if let tasbih = openSnapshot()?.tasbih {
      _ = try TapStore.shared?.tap(tasbih, today: LocalDay(Date()))
    }
    return .result()
  }
}

@available(iOS 17.0, *)
struct NextDhikrIntent: AppIntent {
  static let title: LocalizedStringResource = "widget_next_dhikr"
  static let isDiscoverable = false

  func perform() async throws -> some IntentResult {
    if let tasbih = openSnapshot()?.tasbih {
      try TapStore.shared?.selectNext(tasbih, today: LocalDay(Date()))
    }
    return .result()
  }
}

/// `Aa`: translation ↔ transliteration, remembered on the device.
@available(iOS 17.0, *)
struct ToggleAyahTextIntent: AppIntent {
  static let title: LocalizedStringResource = "widget_show_transliteration"
  static let isDiscoverable = false

  func perform() async throws -> some IntentResult {
    AyahTextChoice.showsTransliteration.toggle()
    return .result()
  }
}

/// The system runs an `AudioPlaybackIntent` in the app's process, which may
/// play in the background. No ajr, and the verse isn't marked as read.
@available(iOS 17.0, *)
struct PlayAyahIntent: AudioPlaybackIntent {
  static let title: LocalizedStringResource = "widget_play_ayah"
  static let isDiscoverable = false

  func perform() async throws -> some IntentResult {
    let day = LocalDay.utcDay(of: Date())
    if await AyahAudio.shared.isPlaying {
      await AyahAudio.shared.stop()
    } else if case .playing = AyahAudioState.load().at(Date(), day: day) {
      // The process that was playing is gone.
      AyahAudioState.idle.save()
    } else if let ayah = openSnapshot()?.ayahs.first(where: { $0.day == day }),
      let url = AyahAudio.url(from: ayah.audioUrl)
    {
      await AyahAudio.shared.play(url, day: day)
    }
    return .result()
  }
}

enum AyahTextChoice {
  private static let key = "nour_widgets_ayah_transliteration"

  static var showsTransliteration: Bool {
    get { UserDefaults(suiteName: WidgetSnapshot.appGroup)?.bool(forKey: key) ?? false }
    set { UserDefaults(suiteName: WidgetSnapshot.appGroup)?.set(newValue, forKey: key) }
  }
}
