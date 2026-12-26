import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/talker/talker.dart';

import 'app_audio_session.dart';
import 'audio_owner.dart';
import 'audio_player_state.dart';

/// The single, app-wide [AudioPlayer] (`just_audio_background` allows only
/// one). Shared by the clip player below and the Quran player
/// (`QuranPlayerPresenter`); [AudioOwnerController] says who drives it.
final AudioPlayer audioPlayer = AudioPlayer();

/// The "ayah player": one-shot recitations (ayah, dua, hadith, reciter
/// previews, quiz audio). Separate logic from the Quran player: starting a
/// clip pauses the Quran player, which stays visible and can be resumed.
final audioPlayerProvider =
    StateNotifierProvider<AudioPlayerPresenter, AudioPlayerState>(
  (ref) => AudioPlayerPresenter(
    player: audioPlayer,
    owner: ref.read(audioOwnerProvider),
  ),
);

class AudioPlayerPresenter extends Presenter<AudioPlayerState> {
  final AudioPlayer player;
  final AudioOwnerController owner;

  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<AudioOwner>? _ownerSub;

  AudioPlayerPresenter({required this.player, required this.owner})
      : super(AudioPlayerState.initial) {
    _bindStreams();
  }

  bool get _isOwner => owner.isOwnedBy(AudioOwner.clip);

  void _bindStreams() {
    // Player events only count while the clip player owns the engine: the
    // Quran player drives the same AudioPlayer.
    _stateSub = player.playerStateStream.listen((s) {
      if (!_isOwner) return;
      final completed = s.processingState == ProcessingState.completed;
      // Restarted from the lock screen / notification: playback mode again.
      if (s.playing && !completed) unawaited(AppAudioSession.instance.enterPlayback());
      state = state.copyWith(
        isPlaying: s.playing && !completed,
        processingState: s.processingState,
      );
      // A finished clip gives the audio focus back (the user's music resumes).
      if (completed) AppAudioSession.instance.leavePlayback();
    }, onError: _onStreamError);
    _positionSub = player.positionStream.listen((p) {
      if (_isOwner) state = state.copyWith(position: p);
    }, onError: _onStreamError);
    _durationSub = player.durationStream.listen((d) {
      if (_isOwner) state = state.copyWith(duration: d);
    }, onError: _onStreamError);
    // Another controller took the engine: this clip is gone.
    _ownerSub = owner.changes.listen((o) {
      if (o != AudioOwner.clip && state != AudioPlayerState.initial) {
        state = AudioPlayerState.initial;
      }
    });
  }

  /// Playback errors (network loss, -11800 on iOS) arrive on the event
  /// stream. Unhandled, they reach the zone handler and are reported to
  /// Crashlytics as fatal crashes.
  void _onStreamError(Object e, StackTrace st) {
    if (!_isOwner) return;
    talker.warning('AudioPlayer (clip) playback error: $e');
    state = state.copyWith(
      errorMessage: e.toString(),
      processingState: ProcessingState.idle,
      isPlaying: false,
    );
  }

  // ── Controls ───────────────────────────────────────────────────────────────

  /// Plays [url] from network. If a different URL is currently loaded the
  /// previous source is replaced. If the same URL is already loaded, this
  /// just resumes/restarts playback.
  Future<void> playFromUrl(
    String url, {
    required String title,
    String? artist,
    String? album,
    String? artUri,
    String? id,
  }) async {
    try {
      if (_isOwner && state.currentUrl == url) {
        // Same source — restart from beginning if completed, else just play.
        if (state.isCompleted) {
          await player.seek(Duration.zero);
        }
        await AppAudioSession.instance.enterPlayback();
        await player.play();
        return;
      }

      // Takes the engine (pauses the Quran player, which keeps its place).
      owner.claim(AudioOwner.clip);
      await player.setVolume(1);

      state = state.copyWith(
        currentUrl: url,
        processingState: ProcessingState.loading,
        position: Duration.zero,
        duration: null,
        errorMessage: null,
      );

      final source = AudioSource.uri(
        Uri.parse(url),
        tag: MediaItem(
          id: id ?? url,
          title: title,
          artist: artist,
          album: album,
          artUri: artUri == null ? null : Uri.parse(artUri),
        ),
      );

      await player.setAudioSource(source);
      await AppAudioSession.instance.enterPlayback();
      await player.play();
    } on PlayerInterruptedException {
      // Superseded by a newer load (another clip or the Quran player).
    } catch (e, st) {
      talker.error('AudioPlayer.playFromUrl failed', e, st);
      if (!_isOwner) return;
      state = state.copyWith(
        errorMessage: e.toString(),
        processingState: ProcessingState.idle,
        isPlaying: false,
      );
    }
  }

  /// No-op when the Quran player owns the engine: pausing a clip must never
  /// pause the Quran.
  Future<void> pause() async {
    if (!_isOwner) return;
    await _guard(player.pause);
  }

  Future<void> resume() async {
    if (!_isOwner) return;
    await AppAudioSession.instance.enterPlayback();
    await _guard(player.play);
  }

  /// Toggle play/pause for the currently loaded source. If [url] is passed
  /// and differs from the current one, [playFromUrl] is invoked instead.
  Future<void> toggle({
    String? url,
    String? title,
    String? artist,
    String? album,
    String? artUri,
    String? id,
  }) async {
    if (url != null && (!_isOwner || state.currentUrl != url)) {
      await playFromUrl(
        url,
        title: title ?? 'Audio',
        artist: artist,
        album: album,
        artUri: artUri,
        id: id,
      );
      return;
    }
    if (!_isOwner) return;
    if (player.playing) {
      await _guard(player.pause);
    } else {
      await AppAudioSession.instance.enterPlayback();
      await _guard(player.play);
    }
  }

  /// Stops the clip. Leaves the Quran player alone if it owns the engine.
  Future<void> stop() async {
    if (!_isOwner) {
      state = AudioPlayerState.initial;
      return;
    }
    await _guard(player.stop);
    owner.release(AudioOwner.clip);
    state = AudioPlayerState.initial;
    await AppAudioSession.instance.leavePlayback();
  }

  Future<void> seek(Duration position) async {
    if (_isOwner) await _guard(() => player.seek(position));
  }

  Future<void> setSpeed(double speed) async {
    if (_isOwner) await _guard(() => player.setSpeed(speed));
  }

  Future<void> setVolume(double volume) async {
    if (_isOwner) await _guard(() => player.setVolume(volume));
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on PlayerInterruptedException {
      // Expected when a newer load supersedes this one.
    } catch (e, st) {
      talker.handle(e, st, 'AudioPlayer (clip)');
    }
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _ownerSub?.cancel();
    super.dispose();
  }
}
