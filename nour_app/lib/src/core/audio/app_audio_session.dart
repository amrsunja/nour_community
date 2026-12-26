import 'package:audio_session/audio_session.dart';
import 'package:flutter/widgets.dart';
import 'package:nour/src/core/utils/talker/talker.dart';

/// Single owner of the platform audio session (iOS `AVAudioSession` category,
/// Android audio focus attributes). No plugin is allowed to change it behind
/// our back: `sound_effect` is a local fork for exactly that reason.
///
/// Two modes:
///  - **idle**: `.ambient` + mix with others. Sound effects (quiz, page turn,
///    splash) never stop the user's own music and respect the silent switch.
///  - **playback**: `.playback`, not mixable. Used while recitation audio
///    (Quran player, ayah / dua / hadith clips) is loaded. Needed for
///    background audio, the lock screen / Control Center controls and
///    interruption handling (calls, other audio apps, Bluetooth).
///
/// On every return to the foreground, playback mode is re-applied while long
/// audio is active (the Hatfa TDW-407 lesson: a plugin that rewrites the
/// category on foreground makes the app lose its Now Playing controls). It is
/// only re-applied while Nour is playing, so opening the app never stops the
/// user's music.
class AppAudioSession with WidgetsBindingObserver {
  AppAudioSession._();

  static final AppAudioSession instance = AppAudioSession._();

  static const _idle = AudioSessionConfiguration(
    avAudioSessionCategory: AVAudioSessionCategory.ambient,
    avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.mixWithOthers,
    avAudioSessionMode: AVAudioSessionMode.defaultMode,
    androidAudioAttributes: AndroidAudioAttributes(
      contentType: AndroidAudioContentType.sonification,
      usage: AndroidAudioUsage.assistanceSonification,
    ),
    androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientMayDuck,
    androidWillPauseWhenDucked: false,
  );

  /// `.playback` + spoken audio, media usage, full focus. Recitation pauses
  /// (never ducks) for calls, navigation prompts and other audio apps, and
  /// resumes after a transient interruption (handled by just_audio).
  static const _playback = AudioSessionConfiguration.speech();

  bool _initialized = false;
  bool _playbackMode = false;

  /// Called once from `main`, before anything plays.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    WidgetsBinding.instance.addObserver(this);
    await _configure(_idle);
  }

  /// Switches to playback mode. Call right before `AudioPlayer.play()`.
  Future<void> enterPlayback() async {
    if (_playbackMode) return;
    _playbackMode = true;
    await _configure(_playback);
  }

  /// Back to idle when recitation audio is fully stopped (not on pause: a
  /// paused Quran keeps its lock-screen controls). Other apps are told they
  /// can resume.
  Future<void> leavePlayback() async {
    if (!_playbackMode) return;
    _playbackMode = false;
    try {
      final session = await AudioSession.instance;
      await session.setActive(
        false,
        avAudioSessionSetActiveOptions: AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation,
      );
    } catch (e, st) {
      talker.handle(e, st, 'AppAudioSession.leavePlayback');
    }
    await _configure(_idle);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _playbackMode) {
      // Fires after every plugin's willEnterForeground hook.
      _configure(_playback, activate: true);
    }
  }

  Future<void> _configure(AudioSessionConfiguration config, {bool activate = false}) async {
    try {
      final session = await AudioSession.instance;
      await session.configure(config);
      if (activate) await session.setActive(true);
    } catch (e, st) {
      talker.handle(e, st, 'AppAudioSession.configure');
    }
  }
}
