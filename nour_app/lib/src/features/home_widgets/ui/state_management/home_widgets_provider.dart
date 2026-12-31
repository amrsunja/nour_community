import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/audio/audio_player_provider.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/features/auth/ui/state_management/auth_provider.dart';
import 'package:nour/src/features/dhikr/data/models/dhikr_tap_batch_model.dart';
import 'package:nour/src/features/dhikr/ui/state_management/dhikr_provider.dart';
import 'package:nour/src/features/mosques/ui/state_management/my_mosques_provider.dart';
import 'package:nour/src/features/premium/ui/state_management/premium_provider.dart';
import 'package:nour/src/features/premium/ui/state_management/reciter_access_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/profile_provider.dart';
import 'package:nour/src/features/profile/ui/state_management/reward_provider.dart';
import 'package:nour/src/features/tools/ui/state_management/prayer_times_provider.dart';

import '../../data/home_widgets_repo.dart';
import '../../data/models/home_widget_snapshot_model.dart';
import '../../domain/home_widget_kind.dart';
import 'home_widgets_snapshot_loader.dart';

/// Keeps the native home-screen widgets in sync with the app
/// (docs/HOME_WIDGETS_IMPLEMENTATION.md). Its state is the last snapshot
/// written on this device.
final homeWidgetsProvider = StateNotifierProvider<HomeWidgetsPresenter, HomeWidgetSnapshotModel?>((ref) {
  final repo = ref.read(homeWidgetsRepoProvider);
  late final HomeWidgetsPresenter presenter;
  final loader = HomeWidgetsSnapshotLoader(
    ref: ref,
    repo: repo,
    onDownloaded: () => presenter.schedule(),
  );
  return presenter = HomeWidgetsPresenter(
    repo: repo,
    load: loader.load,
    signedOut: loader.signedOut,
    onOpened: loader.onAppOpened,
    session: () async {
      final userId = supabaseClient.auth.currentUser?.id;
      if (userId == null || !ref.read(authProvider).isAuthenticated) return null;
      return (await repo.sessionFor(userId)).when((s) => s, (_) => null);
    },
    sendTaps: (batch) => ref.read(dhikrProvider.notifier).addWidgetTaps(batch),
  );
});

/// Sync triggers (§5.3), alive as long as `App`. Kept apart from the
/// presenter, which `AuthPresenter` reads when the session ends.
final homeWidgetsListenerProvider = Provider<void>((ref) {
  void sync(Object? _, Object? _) => ref.read(homeWidgetsProvider.notifier).schedule();

  ref.listen(authProvider.select((s) => s.isAuthenticated), sync);
  ref.listen(l10nProvider, sync);
  ref.listen(premiumProvider.select((s) => (s.status, s.serverConfirmed, s.fromCache)), sync);
  ref.listen(myMosquesProvider.select((s) => (s.principal?.id, s.prayerDays, s.loadFailed)), sync);
  // Calculation method and location both end in newly computed times.
  ref.listen(prayerTimesProvider.select((s) => (s.settings.method, s.times)), sync);
  ref.listen(
    profileProvider.select((s) => (s.profile?.streakDays, s.profile?.lastStreakDate, s.profile?.isMosqueAccount)),
    sync,
  );
  ref.listen<List<DateTime>?>(rewardProvider.select((s) => s.completedDays), sync);
  ref.listen(dhikrProvider.select((s) => (s.dhikrs, s.progressByDhikrId, s.progressDay)), sync);
  ref.listen(playbackReciterProvider, sync);

  // One recitation at a time: the ayah widget plays with a native player, in
  // the app's process on iOS, so the system doesn't stop one for the other.
  final repo = ref.read(homeWidgetsRepoProvider);
  if (repo.isSupported) {
    repo.listenAudio(() async {
      if (audioPlayer.playing) await audioPlayer.pause();
    });
    final playing = audioPlayer.playingStream.where((p) => p).listen((_) => unawaited(repo.stopAudio()));
    ref.onDispose(playing.cancel);
  }
});

/// A failed sync only logs: widgets must never show an error in the app.
class HomeWidgetsPresenter extends Presenter<HomeWidgetSnapshotModel?> {
  HomeWidgetsPresenter({
    required this.repo,
    required this.load,
    required this.signedOut,
    required this.session,
    required this.sendTaps,
    this.onOpened,
    this.debounce = const Duration(milliseconds: 500),
  }) : super(null);

  final HomeWidgetsRepo repo;

  /// Builds the snapshot to write from the previous one; null = no session,
  /// nothing to sync.
  final Future<HomeWidgetSnapshotModel?> Function(HomeWidgetSnapshotModel? previous) load;

  /// Snapshot of a signed-out device: no prayers, no Premium.
  final HomeWidgetSnapshotModel Function() signedOut;

  /// Local id of the signed-in session, null without one.
  final Future<String?> Function() session;

  /// Sends one batch of tasbih taps to the server.
  final Future<DhikrTapResult> Function(DhikrTapBatchModel batch) sendTaps;

  /// Refreshes what may have changed while the app was closed. Runs after the
  /// taps are sent and before the snapshot is built.
  final Future<void> Function()? onOpened;
  final Duration debounce;

  Timer? _debounce;
  bool _started = false;
  bool _running = false;
  bool _again = false;

  /// Redraw even when the snapshot didn't change: after opening the app, a
  /// widget left in the "Open Nour" state or an Android alarm dropped by a
  /// force stop must recover.
  bool _refreshNative = false;

  /// Bumped when the session ends so a sync in progress can't write the
  /// previous user's data back.
  int _generation = 0;

  Future<HomeWidgetSnapshotModel?>? _flushing;

  /// Call once local settings are loaded (the snapshot needs the language).
  void start() {
    _started = true;
    onAppOpened();
  }

  /// Cold start and app resume.
  void onAppOpened() {
    _refreshNative = true;
    schedule();
  }

  /// Debounced sync; safe to call from any trigger.
  void schedule() {
    if (!_started || !repo.isSupported) return;
    _debounce?.cancel();
    _debounce = Timer(debounce, () => unawaited(_run()));
  }

  /// Session ended: nothing of the previous user may stay on the home screen.
  Future<void> clear() async {
    _generation++;
    _debounce?.cancel();
    if (!repo.isSupported) return;
    final snapshot = signedOut();
    state = snapshot;
    // First the document, so a tap can't be counted any more, then the taps.
    (await repo.write(snapshot)).when((_) {}, _log);
    (await repo.clearNative()).when((_) {}, _log);
    (await repo.refreshNative(snapshot, HomeWidgetKind.values.toSet())).when((_) {}, _log);
  }

  /// Call before the session ends: taps can only be sent by their owner. The
  /// ones that can't be sent now (offline) are lost with the session.
  Future<void> flushBeforeSignOut({Duration timeout = const Duration(seconds: 6)}) async {
    if (!_started || !repo.isSupported) return;
    try {
      await _flushTaps(state ?? (await repo.read()).when((s) => s, (_) => null)).timeout(timeout);
    } catch (e) {
      talker.warning('home widgets: taps not sent before sign out: $e');
    }
  }

  /// Sends the pending tasbih taps (§6.4) and returns the snapshot now stored.
  ///
  /// Interrupted at any step, a tap is neither lost nor doubled: the server
  /// applies a batch once, the count and the batch id are written together, and
  /// native code erases a batch only after that.
  Future<HomeWidgetSnapshotModel?> _flushTaps(HomeWidgetSnapshotModel? stored) async {
    while (_flushing != null) {
      stored = await _flushing ?? stored;
    }
    final run = _flushing = _flush(stored);
    try {
      return await run;
    } finally {
      _flushing = null;
    }
  }

  Future<HomeWidgetSnapshotModel?> _flush(HomeWidgetSnapshotModel? stored) async {
    final gen = _generation;
    bool stale() => gen != _generation || !mounted;

    var snapshot = stored;
    final session = await this.session();
    if (session == null || stale()) return snapshot;

    // Batches applied last time whose deletion may have been interrupted.
    final carried = snapshot?.tasbih?.appliedBatches ?? const <String>[];
    if (carried.isNotEmpty) {
      final deleted = (await repo.deleteTaps(carried)).when((_) => true, (failure) {
        _log(failure);
        return false;
      });
      _acknowledged = deleted ? {..._acknowledged, ...carried} : _acknowledged;
    }

    final batches = (await repo.closeTaps(session)).when((b) => b, (failure) {
      _log(failure);
      return const <DhikrTapBatchModel>[];
    });
    for (final batch in batches) {
      if (stale()) return snapshot;
      final result = await sendTaps(batch);
      if (result.outcome == DhikrTapOutcome.retry || stale()) return snapshot;

      final tasbih = snapshot?.tasbih;
      if (result.outcome == DhikrTapOutcome.counted && tasbih != null && tasbih.session == session) {
        final next = snapshot!.withTasbih(tasbih.withServerCount(
          batchId: batch.id,
          dhikrId: batch.dhikrId,
          day: batch.day,
          count: result.count!,
        ));
        final written = (await repo.write(next)).when((_) => true, (failure) {
          _log(failure);
          return false;
        });
        if (!written) return snapshot;
        snapshot = next;
        if (!stale()) state = next;
        _tapsChanged = true;
      }
      (await repo.deleteTaps([batch.id])).when((_) {}, _log);
    }
    return snapshot;
  }

  /// Batches native code has erased: their ids can leave the snapshot.
  Set<String> _acknowledged = {};
  bool _tapsChanged = false;

  Future<void> _run() async {
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      do {
        _again = false;
        await _sync();
      } while (_again && mounted);
    } catch (e, st) {
      talker.handle(e, st, 'home_widgets_sync');
    } finally {
      _running = false;
    }
  }

  Future<void> _sync() async {
    final gen = _generation;
    bool stale() => gen != _generation || !mounted;

    final stored = state ?? (await repo.read()).when((s) => s, (_) => null);
    if (stale()) return;
    final previous = await _flushTaps(stored);
    if (stale()) return;
    final opened = _refreshNative;
    if (opened) await onOpened?.call();
    if (stale()) return;

    final next = await load(_withoutAcknowledged(previous));
    if (next == null || stale()) return;

    // One write a day at least, so the 30-day window keeps moving.
    final changed = previous == null ? HomeWidgetKind.values.toSet() : previous.changedKinds(next);
    final sameDay = previous != null && _sameDay(previous.generatedAt, next.generatedAt);
    final unchanged = changed.isEmpty && sameDay;
    if (unchanged && !opened && !_tapsChanged) {
      state = previous;
      return;
    }

    if (!unchanged) {
      final written = (await repo.write(next)).when((_) => true, (failure) {
        _log(failure);
        return false;
      });
      if (!written || stale()) return;
    }
    state = unchanged ? previous : next;
    final kinds = opened || !sameDay
        ? HomeWidgetKind.values.toSet()
        : {...changed, if (_tapsChanged) HomeWidgetKind.tasbih};
    if (opened) _refreshNative = false;
    _tapsChanged = false;
    (await repo.refreshNative(next, kinds)).when((_) {}, _log);
  }

  HomeWidgetSnapshotModel? _withoutAcknowledged(HomeWidgetSnapshotModel? snapshot) {
    final tasbih = snapshot?.tasbih;
    if (tasbih == null || _acknowledged.isEmpty) return snapshot;
    final kept = [for (final id in tasbih.appliedBatches) if (!_acknowledged.contains(id)) id];
    _acknowledged = {};
    return snapshot!.withTasbih(tasbih.withApplied(kept));
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  void _log(Object failure) => talker.warning('home widgets: $failure');

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}
