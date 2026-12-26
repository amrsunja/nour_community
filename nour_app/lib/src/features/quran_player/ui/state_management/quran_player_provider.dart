import 'dart:async';

import 'package:flutter/services.dart' show PlatformException;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:nour/src/core/audio/app_audio_session.dart';
import 'package:nour/src/core/audio/audio_artwork.dart';
import 'package:nour/src/core/audio/audio_owner.dart';
import 'package:nour/src/core/audio/audio_player_provider.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/network/internet_provider.dart';
import 'package:nour/src/core/utils/enums/reciter_type.dart';
import 'package:nour/src/core/utils/islamic_tools/quran_tool.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/features/premium/ui/state_management/reciter_access_provider.dart';

import '../../data/datasources/quran_player_local_datasource.dart';
import '../../data/models/quran_listening_position_model.dart';
import 'quran_player_state.dart';

/// The Quran player (free for everyone). Separate logic from the clip player
/// (`audioPlayerProvider`), sharing the same engine: see [AudioOwner].
final quranPlayerProvider = StateNotifierProvider<QuranPlayerPresenter, QuranPlayerState>((ref) {
  final presenter = QuranPlayerPresenter(
    player: audioPlayer,
    owner: ref.read(audioOwnerProvider),
    local: ref.read(quranPlayerLocalDataProvider),
    internet: ref.read(internetProvider),
    // Premium reciters fall back to a free one for free users (04 §5.4).
    readReciter: () => ref.read(playbackReciterProvider),
    readLangCode: () => ref.read(l10nProvider).localeName,
  );
  // The user picked another reciter (settings or the player's sheet): switch
  // now, on the same ayah. A Premium lapse only changes the reciter at the
  // next load, so a playing recitation is never cut.
  ref.listen<ReciterType>(favoriteReciterProvider, (_, _) => presenter.onReciterChosen());
  return presenter;
});

/// Bottom space the tab pages keep free for the mini-player, so it never
/// hides content.
final quranMiniPlayerInsetProvider = Provider<double>((ref) {
  final visible = ref.watch(quranPlayerProvider.select((s) => s.isActive));
  return visible ? kQuranMiniPlayerHeight + kQuranMiniPlayerGap : 0;
});

const double kQuranMiniPlayerHeight = 60;
const double kQuranMiniPlayerGap = 10;

/// One item of the playlist: an ayah file, or the basmala ([ayah] = 0) that
/// opens every surah except Al-Fatiha (where it is ayah 1) and At-Tawbah.
class _Entry {
  const _Entry(this.surah, this.ayah);
  final int surah;
  final int ayah;
}

/// Plays a surah as a playlist of per-ayah files from the `quran` package's
/// CDN: it's the only format every reciter has (full-surah files exist only
/// for Alafasy), it starts at any ayah, and it tells which ayah is recited.
///
/// - Surahs chain without stopping: the next surah is appended to the
///   playlist a few ayahs before the end, so the lock screen keeps working.
/// - Lock screen / notification previous-next move by ayah.
/// - The position (surah + ayah) is saved locally on every ayah.
/// - Errors (network loss, iOS -11800) are caught: playback stops, and it is
///   retried when the connection comes back. Nothing reaches the zone handler
///   (which reports fatal crashes to Crashlytics).
class QuranPlayerPresenter extends Presenter<QuranPlayerState> {
  QuranPlayerPresenter({
    required this.player,
    required this.owner,
    required this.local,
    required this.internet,
    required this.readReciter,
    required this.readLangCode,
  }) : super(const QuranPlayerState()) {
    _bindStreams();
    _restore();
  }

  final AudioPlayer player;
  final AudioOwnerController owner;
  final QuranPlayerLocalDatasource local;
  final InternetConnection internet;
  final ReciterType Function() readReciter;
  final String Function() readLangCode;

  final _subs = <StreamSubscription<dynamic>>[];
  StreamSubscription<InternetStatus>? _internetSub;

  /// Mirror of the player's sequence.
  List<_Entry> _entries = const [];

  /// The playlist is loaded in the engine (false after a clip took it).
  bool _loaded = false;

  /// A new playlist is being handed to the engine.
  bool _swapping = false;

  /// Last surah appended to the playlist.
  int _lastQueuedSurah = 0;
  bool _appending = false;

  /// Incremented on every load. A load whose generation is stale was
  /// superseded (its "Loading interrupted" error is expected).
  int _loadGeneration = 0;

  ReciterType _reciter = ReciterType.defaultReciter;

  bool get _isOwner => owner.isOwnedBy(AudioOwner.quran);
  bool get _ready => _loaded && _isOwner;

  // ── Streams ────────────────────────────────────────────────────────────────

  void _bindStreams() {
    _subs.add(
      player.playerStateStream.listen((s) {
        if (!_isOwner) return;
        final completed = s.processingState == ProcessingState.completed;
        // Started from the lock screen / notification / headset: make sure the
        // session is in playback mode (background, Now Playing).
        if (s.playing) unawaited(AppAudioSession.instance.enterPlayback());
        state = state.copyWith(
          isPlaying: s.playing && !completed,
          isLoading: s.processingState == ProcessingState.loading || s.processingState == ProcessingState.buffering,
        );
        // End of the Quran (114:6 finished): stop at the last ayah.
        if (completed) unawaited(_guard(player.pause));
      }, onError: _onPlaybackError),
    );

    _subs.add(player.playbackEventStream.listen((_) {}, onError: _onPlaybackError));

    _subs.add(
      player.currentIndexStream.listen((index) {
        if (index != null) _onIndex(index);
      }, onError: _onPlaybackError),
    );

    _subs.add(
      player.createPositionStream().listen((p) {
        if (_ready) state = state.copyWith(position: p);
      }, onError: _onPlaybackError),
    );

    _subs.add(
      player.durationStream.listen((d) {
        if (_ready) state = state.copyWith(duration: d);
      }, onError: _onPlaybackError),
    );

    // A clip (ayah, dua, hadith…) took the engine: stay visible, paused, and
    // reload the playlist at the same ayah when resumed.
    _subs.add(
      owner.changes.listen((o) {
        if (o == AudioOwner.quran || !_loaded) return;
        _loaded = false;
        state = state.copyWith(isPlaying: false, isLoading: false);
      }),
    );
  }

  /// The engine moved to playlist item [index] (auto-advance, lock screen,
  /// seek). Ignored while a new playlist is being set: indexes of the old
  /// one would map to the wrong ayah.
  void _onIndex(int index) {
    if (!_ready || _swapping || index >= _entries.length) return;
    final entry = _entries[index];
    if (entry.surah != state.surahNumber || entry.ayah != state.ayahNumber) {
      state = state.copyWith(surahNumber: entry.surah, ayahNumber: entry.ayah, position: Duration.zero, duration: null);
      _persist();
    }
    unawaited(_maybeQueueNextSurah(index));
  }

  void _onPlaybackError(Object e, StackTrace st) {
    if (!_isOwner) return;
    talker.warning('QuranPlayer playback error: $e');
    _markError();
  }

  void _markError() {
    state = state.copyWith(hasError: true, isPlaying: false, isLoading: false);
    _watchConnection();
  }

  /// Retry once the device is back online. Only listened while in error:
  /// the checker pings the network periodically.
  void _watchConnection() {
    _internetSub ??= internet.onStatusChange.listen((status) {
      if (status == InternetStatus.connected && state.hasError && state.isActive) {
        _stopWatchingConnection();
        unawaited(retry());
      }
    });
  }

  void _stopWatchingConnection() {
    _internetSub?.cancel();
    _internetSub = null;
  }

  // ── Restore / persist ──────────────────────────────────────────────────────

  Future<void> _restore() async {
    final saved = await local.read();
    if (saved == null || state.isActive) return;
    if (!_validPosition(saved.surahNumber, saved.ayahNumber)) return;
    state = state.copyWith(
      // The mini-player comes back on launch, paused, unless it was closed.
      isActive: !saved.dismissed,
      surahNumber: saved.surahNumber,
      ayahNumber: saved.ayahNumber,
      reciter: readReciter(),
    );
  }

  void _persist({bool dismissed = false}) {
    unawaited(
      local.write(
        QuranListeningPositionModel(surahNumber: state.surahNumber, ayahNumber: state.ayahNumber, dismissed: dismissed),
      ),
    );
  }

  // ── Playlist ───────────────────────────────────────────────────────────────

  static List<_Entry> _entriesFor(int surah) => [
    if (surah != 1 && surah != 9) _Entry(surah, 0),
    for (var a = 1; a <= QuranTool.getVersesCount(surah); a++) _Entry(surah, a),
  ];

  AudioSource _sourceFor(_Entry e, Uri? artUri) {
    final surah = QuranTool.getSurah(e.surah);
    // The basmala is Al-Fatiha 1:1 in the reciter's voice.
    final url = e.ayah == 0
        ? QuranTool.getVerseAudioUrl(1, 1, reciter: _reciter)
        : QuranTool.getVerseAudioUrl(e.surah, e.ayah, reciter: _reciter);
    return AudioSource.uri(
      Uri.parse(url),
      tag: MediaItem(
        id: 'quran:${_reciter.name}:${e.surah}:${e.ayah}',
        title: QuranTool.localizedSurahName(surah, readLangCode()),
        artist: _reciter.displayName,
        album: 'Nour',
        artUri: artUri,
      ),
    );
  }

  /// Loads [surah] in the engine and starts at [ayah] (0 = basmala).
  Future<void> _load({required int surah, required int ayah, bool play = true}) async {
    if (!_validPosition(surah, ayah)) return;
    final generation = ++_loadGeneration;
    _stopWatchingConnection();

    _swapping = false;
    // Takes the engine: a playing clip stops.
    owner.claim(AudioOwner.quran);
    _reciter = readReciter();
    _entries = _entriesFor(surah);
    _lastQueuedSurah = surah;
    _appending = false;
    _loaded = true;

    var index = _entries.indexWhere((e) => e.ayah == ayah);
    if (index < 0) index = 0;
    final start = _entries[index];

    state = state.copyWith(
      isActive: true,
      surahNumber: start.surah,
      ayahNumber: start.ayah,
      reciter: _reciter,
      isLoading: true,
      isPlaying: false,
      hasError: false,
      position: Duration.zero,
      duration: null,
    );
    _persist();

    try {
      final artUri = await AudioArtwork.nour();
      if (generation != _loadGeneration) return;
      await player.setVolume(state.volume);
      _swapping = true;
      try {
        await player.setAudioSources(
          [for (final e in _entries) _sourceFor(e, artUri)],
          initialIndex: index,
          initialPosition: Duration.zero,
        );
      } finally {
        if (generation == _loadGeneration) _swapping = false;
      }
      if (generation != _loadGeneration) return;
      _onIndex(player.currentIndex ?? index);
      if (play) {
        await AppAudioSession.instance.enterPlayback();
        // play() completes only when playback pauses: don't await it.
        unawaited(_guard(player.play));
      } else {
        state = state.copyWith(isLoading: false);
      }
    } on PlayerInterruptedException {
      // Superseded by a newer load.
    } on PlatformException catch (e) {
      if (generation != _loadGeneration || e.code == 'abort') return;
      talker.warning('QuranPlayer load failed: ${e.code} ${e.message}');
      _markError();
    } catch (e, st) {
      if (generation != _loadGeneration) return;
      talker.handle(e, st, 'QuranPlayer load');
      _markError();
    }
  }

  /// Appends the next surah a few ayahs before the end of the playlist.
  Future<void> _maybeQueueNextSurah(int index) async {
    if (_appending || !_ready) return;
    if (index < _entries.length - 3 || _lastQueuedSurah >= QuranTool.totalSurahs) return;
    _appending = true;
    final generation = _loadGeneration;
    final next = _lastQueuedSurah + 1;
    final more = _entriesFor(next);
    try {
      final artUri = await AudioArtwork.nour();
      if (generation != _loadGeneration || !_ready) return;
      await player.addAudioSources([for (final e in more) _sourceFor(e, artUri)]);
      if (generation != _loadGeneration) return;
      _entries = [..._entries, ...more];
      _lastQueuedSurah = next;
    } catch (e, st) {
      talker.handle(e, st, 'QuranPlayer queue next surah');
    } finally {
      if (generation == _loadGeneration) _appending = false;
    }
  }

  int? _indexOf(int surah, int ayah) {
    final i = _entries.indexWhere((e) => e.surah == surah && e.ayah == ayah);
    return i < 0 ? null : i;
  }

  // ── Controls ───────────────────────────────────────────────────────────────

  /// Plays [surah] from [fromAyah]. Without [fromAyah]: keeps going if that
  /// surah is already playing, resumes at the saved ayah if the user stopped
  /// in it, else starts at the beginning.
  Future<void> playSurah(int surah, {int? fromAyah}) async {
    if (fromAyah == null && state.isActive && state.surahNumber == surah) {
      if (!state.isPlaying) await play();
      return;
    }
    final ayah = fromAyah ?? (state.surahNumber == surah ? state.ayahNumber : _firstEntryAyah(surah));
    if (_ready) {
      final index = _indexOf(surah, ayah);
      if (index != null) {
        await _guard(() => player.seek(Duration.zero, index: index));
        await play();
        return;
      }
    }
    await _load(surah: surah, ayah: ayah);
  }

  Future<void> play() async {
    if (!state.isActive && !_ready) return;
    if (!_ready || state.hasError) {
      await _load(surah: state.surahNumber, ayah: state.ayahNumber);
      return;
    }
    if (player.processingState == ProcessingState.completed) {
      await _guard(() => player.seek(Duration.zero, index: 0));
    }
    await AppAudioSession.instance.enterPlayback();
    unawaited(_guard(player.play));
  }

  Future<void> pause() async {
    if (_ready) await _guard(player.pause);
  }

  Future<void> togglePlay() => state.isPlaying ? pause() : play();

  Future<void> retry() => _load(surah: state.surahNumber, ayah: state.ayahNumber);

  Future<void> nextAyah() async {
    if (_ready && player.hasNext) {
      await _guard(player.seekToNext);
      if (!state.isPlaying) await play();
      return;
    }
    final next = _nextPosition(state.surahNumber, state.ayahNumber);
    if (next != null) await _load(surah: next.surah, ayah: next.ayah);
  }

  Future<void> previousAyah() async {
    // Standard player behaviour: first restart the current ayah.
    if (_ready && state.position > const Duration(seconds: 3)) {
      await _guard(() => player.seek(Duration.zero));
      return;
    }
    if (_ready && player.hasPrevious) {
      await _guard(player.seekToPrevious);
      if (!state.isPlaying) await play();
      return;
    }
    final prev = _previousPosition(state.surahNumber, state.ayahNumber);
    if (prev != null) await _load(surah: prev.surah, ayah: prev.ayah);
  }

  Future<void> nextSurah() async {
    if (!state.hasNextSurah) return;
    final s = state.surahNumber + 1;
    await playSurah(s, fromAyah: _firstEntryAyah(s));
  }

  Future<void> previousSurah() async {
    if (!state.hasPreviousSurah) return;
    final s = state.surahNumber - 1;
    await playSurah(s, fromAyah: _firstEntryAyah(s));
  }

  /// Jumps to [ayah] of the current surah (progress bar, ayah carousel).
  /// `0` is the basmala, for the surahs that open with one.
  Future<void> seekToAyah(int ayah) async {
    final target = ayah.clamp(state.hasBasmala ? 0 : 1, state.versesCount);
    if (target == state.ayahNumber) return;
    await playSurah(state.surahNumber, fromAyah: target);
  }

  Future<void> setVolume(double volume) async {
    final v = volume.clamp(0.0, 1.0);
    state = state.copyWith(volume: v);
    if (_ready) await _guard(() => player.setVolume(v));
  }

  /// Swipe down on the mini-player: stop and close. The position is kept for
  /// the next play of that surah.
  Future<void> dismiss() async {
    // State first, synchronously: the swiped-away mini-player must leave the
    // tree in this frame.
    _loadGeneration++;
    _stopWatchingConnection();
    final wasOwner = _isOwner;
    _loaded = false;
    state = state.copyWith(isActive: false, isPlaying: false, isLoading: false, hasError: false);
    _persist(dismissed: true);
    if (wasOwner) {
      owner.release(AudioOwner.quran);
      await _guard(player.stop);
      await AppAudioSession.instance.leavePlayback();
    }
  }

  /// The favourite reciter changed: reload on the same ayah with the new voice.
  void onReciterChosen() {
    final reciter = readReciter();
    if (reciter == _reciter && reciter == state.reciter) return;
    if (_ready) {
      unawaited(_load(surah: state.surahNumber, ayah: state.ayahNumber, play: state.isPlaying));
    } else {
      state = state.copyWith(reciter: reciter);
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  static int _firstEntryAyah(int surah) => (surah == 1 || surah == 9) ? 1 : 0;

  static bool _validPosition(int surah, int ayah) {
    if (surah < 1 || surah > QuranTool.totalSurahs) return false;
    final min = _firstEntryAyah(surah);
    return ayah >= min && ayah <= QuranTool.getVersesCount(surah);
  }

  static _Entry? _nextPosition(int surah, int ayah) {
    if (ayah < QuranTool.getVersesCount(surah)) return _Entry(surah, ayah + 1);
    if (surah < QuranTool.totalSurahs) return _Entry(surah + 1, _firstEntryAyah(surah + 1));
    return null;
  }

  static _Entry? _previousPosition(int surah, int ayah) {
    if (ayah > _firstEntryAyah(surah)) return _Entry(surah, ayah - 1);
    if (surah > 1) return _Entry(surah - 1, QuranTool.getVersesCount(surah - 1));
    return null;
  }

  /// just_audio throws iOS AVFoundation failures from play / seek / pause.
  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on PlayerInterruptedException {
      // Expected when a newer load supersedes this one.
    } on PlatformException catch (e) {
      if (e.code == 'abort') return;
      talker.warning('QuranPlayer operation failed: ${e.code} ${e.message}');
      if (_isOwner) _markError();
    } catch (e, st) {
      talker.handle(e, st, 'QuranPlayer');
      if (_isOwner) _markError();
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _stopWatchingConnection();
    super.dispose();
  }
}
