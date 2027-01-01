import AVFoundation
import WidgetKit

/// Recitation started from the ayah widget (§5.6). `PlayAyahIntent` runs in
/// the app's process, maybe without a Flutter engine: a small native player,
/// separate from the app's own one (`just_audio`).
///
/// No Now Playing entry: it belongs to the app's Quran player, and a verse
/// lasts a few seconds. Pause is in the widget.
@MainActor
final class AyahAudio: NSObject {
  static let shared = AyahAudio()

  /// Set by `WidgetsPlugin`: pauses the app's player.
  var onStart: (() -> Void)?

  private var player: AVPlayer?
  private var observers: [NSObjectProtocol] = []
  private var previousCategory: (AVAudioSession.Category, AVAudioSession.CategoryOptions)?

  var isPlaying: Bool { player != nil }

  /// Only the recitations of the app: `https` and the CDN of
  /// `QuranTool.getVerseAudioUrl`.
  nonisolated static func url(from text: String?) -> URL? {
    guard let text, let url = URL(string: text), url.scheme == "https",
      url.host == "cdn.islamic.network"
    else { return nil }
    return url
  }

  /// Returns once the sound starts, or can't.
  func play(_ url: URL, day: Int) async {
    stop()
    onStart?()

    let session = AVAudioSession.sharedInstance()
    let category = (session.category, session.categoryOptions)
    let item = AVPlayerItem(url: url)
    let player = AVPlayer(playerItem: item)
    self.player = player
    previousCategory = category
    do {
      try session.setCategory(.playback, mode: .spokenAudio)
      try session.setActive(true)
    } catch {
      return finish(failedDay: day)
    }
    observe(item, day: day)
    player.play()

    // 12 s for the first sound, then "unavailable" (offline, server down).
    for _ in 0..<120 {
      guard self.player === player else { return }  // stopped, or a newer verse
      if item.status == .failed { return finish(failedDay: day) }
      if player.timeControlStatus == .playing {
        let duration = item.duration.seconds
        let left = duration.isFinite ? duration : 180
        AyahAudioState.playing(day: day, until: Date().addingTimeInterval(left + 1)).save()
        return
      }
      try? await Task.sleep(nanoseconds: 100_000_000)
    }
    finish(failedDay: day)
  }

  /// `restoreSession` is false when the app's player is taking over.
  func stop(restoreSession: Bool = true) {
    guard player != nil else {
      // Left by a process that was killed while playing.
      if case .playing = AyahAudioState.load() { AyahAudioState.idle.save() }
      return
    }
    release(restoreSession: restoreSession)
    AyahAudioState.idle.save()
    WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.ayah.rawValue)
  }

  private func finish(failedDay: Int?) {
    release(restoreSession: true)
    if let failedDay {
      AyahAudioState.unavailable(day: failedDay, until: Date().addingTimeInterval(60)).save()
    } else {
      AyahAudioState.idle.save()
    }
    WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.ayah.rawValue)
  }

  private func release(restoreSession: Bool) {
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    player?.pause()
    player = nil
    guard restoreSession else { return }
    let session = AVAudioSession.sharedInstance()
    // The user's music resumes.
    try? session.setActive(false, options: .notifyOthersOnDeactivation)
    if let (category, options) = previousCategory {
      try? session.setCategory(category, options: options)
    }
    previousCategory = nil
  }

  private func observe(_ item: AVPlayerItem, day: Int) {
    func on(_ name: Notification.Name, _ object: Any?, _ body: @escaping @MainActor (Notification) -> Void) {
      observers.append(
        NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { note in
          MainActor.assumeIsolated { body(note) }
        })
    }
    on(.AVPlayerItemDidPlayToEndTime, item) { [weak self] _ in self?.finish(failedDay: nil) }
    on(.AVPlayerItemFailedToPlayToEndTime, item) { [weak self] _ in self?.finish(failedDay: day) }
    // A call, Siri, another app.
    on(AVAudioSession.interruptionNotification, nil) { [weak self] note in
      let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
      if type == AVAudioSession.InterruptionType.began.rawValue { self?.finish(failedDay: nil) }
    }
    // Headphones unplugged.
    on(AVAudioSession.routeChangeNotification, nil) { [weak self] note in
      let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
      if reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
        self?.finish(failedDay: nil)
      }
    }
  }
}

/// State of the play button, shared with the extension. Every state but `idle`
/// ends by itself, so a killed process can't leave the button on "pause".
enum AyahAudioState: Equatable {
  case idle
  case playing(day: Int, until: Date)
  case unavailable(day: Int, until: Date)

  private static let key = "nour_widgets_audio"
  private static var defaults: UserDefaults? { UserDefaults(suiteName: WidgetSnapshot.appGroup) }

  var until: Date? {
    switch self {
    case .idle: return nil
    case .playing(_, let until), .unavailable(_, let until): return until
    }
  }

  /// State of the button for the verse of `day`.
  func at(_ now: Date, day: Int) -> AyahAudioState {
    switch self {
    case .playing(let d, let until), .unavailable(let d, let until):
      return d == day && now < until ? self : .idle
    case .idle: return .idle
    }
  }

  func save() {
    switch self {
    case .idle: Self.defaults?.removeObject(forKey: Self.key)
    case .playing(let day, let until):
      Self.defaults?.set(["playing", day, until.timeIntervalSince1970], forKey: Self.key)
    case .unavailable(let day, let until):
      Self.defaults?.set(["unavailable", day, until.timeIntervalSince1970], forKey: Self.key)
    }
  }

  static func load() -> AyahAudioState {
    guard let raw = defaults?.array(forKey: key), raw.count == 3, let day = raw[1] as? Int,
      let time = raw[2] as? Double
    else { return .idle }
    let until = Date(timeIntervalSince1970: time)
    return raw[0] as? String == "playing"
      ? .playing(day: day, until: until) : .unavailable(day: day, until: until)
  }
}
