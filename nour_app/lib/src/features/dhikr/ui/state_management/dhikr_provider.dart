import 'package:collection/collection.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';

import '../../data/dhikr_repo.dart';
import '../../data/models/dhikr_progress_model.dart';
import '../../data/models/dhikr_tap_batch_model.dart';
import 'dhikr_state.dart';

final dhikrProvider =
    StateNotifierProvider<DhikrPresenter, DhikrState>((ref) {
  return DhikrPresenter(
    repo: ref.read(dhikrRepoProvider),
    appEvents: ref.read(appEventProvider),
  );
});

class DhikrPresenter extends Presenter<DhikrState> {
  final DhikrRepo repo;
  final AppEvents appEvents;

  DhikrPresenter({
    required this.repo,
    required this.appEvents,
  }) : super(const DhikrState());

  Future<void> _queue = Future.value();

  /// Runs the reads and writes of the count one after the other. The app saves
  /// an absolute count and the home-screen widget sends increments: a save
  /// computed before an increment, and sent after it, would erase it.
  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> init() async {
    state = state.copyWith(isLoading: true);

    final dhikrsRes = await repo.getDhikrs();
    if (!mounted) return;
    dhikrsRes.when(
      (dhikrs) => state = state.copyWith(dhikrs: dhikrs),
      (error) => appEvents.send(ShowErrorEvent(error)),
    );

    await _loadProgress(onError: (error) => appEvents.send(ShowErrorEvent(error)));
    if (!mounted) return;
    state = state.copyWith(isLoading: false);
  }

  /// Reloads today's counts without showing errors (app resumed, taps sent
  /// from the widget, new day).
  Future<void> refreshProgress() => _loadProgress();

  Future<void> _loadProgress({void Function(dynamic error)? onError}) => _serial(() async {
        final now = DateTime.now();
        final progressRes = await repo.getTodayProgress();
        final ajrRes = await repo.getTodayDhikrAjr();
        if (!mounted) return;

        progressRes.when(
          (progress) => state = state.copyWith(
            progressByDhikrId: {for (final p in progress) p.dhikrId: p},
            progressDay: DateTime(now.year, now.month, now.day),
          ),
          (error) => onError?.call(error),
        );
        ajrRes.when(
          (earned) => state = state.copyWith(earnedAjrByDhikrId: earned),
          (error) => onError?.call(error),
        );
      });

  /// Adds the [added] taps of the dhikr page to the latest known count. Called
  /// when the user taps "I'm done", switches dhikr or pops the page. The DB
  /// trigger owns completion + ajr. Returns false if nothing was saved.
  Future<bool> addProgress({required int dhikrId, required int added}) => _serial(() async {
        // Nothing changed → skip the round-trip.
        if (added <= 0) return true;
        return _save(dhikrId, state.currentCountOf(dhikrId) + added);
      });

  /// "Restart" on the dhikr list. Ajr already earned today is kept.
  Future<bool> resetProgress(int dhikrId) => _serial(() async {
        if (state.currentCountOf(dhikrId) == 0) return true;
        return _save(dhikrId, 0);
      });

  /// Only inside [_serial].
  Future<bool> _save(int dhikrId, int count) async {
    final response = await repo.saveProgress(dhikrId: dhikrId, count: count);
    if (!mounted) return false;

    return response.when(
      (saved) {
        _setProgress(saved);
        return true;
      },
      (error) {
        appEvents.send(ShowErrorEvent(error));
        return false;
      },
    );
  }

  /// Sends taps counted on the home screen and takes over the server count.
  Future<DhikrTapResult> addWidgetTaps(DhikrTapBatchModel batch) => _serial(() async {
        final result = await repo.addTapBatch(batch);
        final count = result.count;
        final now = DateTime.now();
        final day = DateTime.tryParse(batch.day);
        final today = day != null && day.year == now.year && day.month == now.month && day.day == now.day;
        if (mounted && count != null && today) {
          final minCount = state.dhikrs.firstWhereOrNull((d) => d.id == batch.dhikrId)?.minCount ?? 0;
          _setProgress(DhikrProgressModel(
            dhikrId: batch.dhikrId,
            currentCount: count,
            isCompleted: minCount > 0 && count >= minCount,
            progressDate: day,
          ));
        }
        return result;
      });

  void _setProgress(DhikrProgressModel saved) {
    final next = Map<int, DhikrProgressModel>.from(state.progressByDhikrId)
      ..[saved.dhikrId] = saved;

    // Keep the running ajr total in sync with the trigger's high-water mark:
    // total today = ajr * floor(maxCountReached / minCount). The trigger
    // never claws back, so we only ever raise the stored value.
    final dhikr = state.dhikrs.firstWhereOrNull((d) => d.id == saved.dhikrId);
    final earned = Map<int, int>.from(state.earnedAjrByDhikrId);
    if (dhikr != null && dhikr.minCount > 0) {
      final live = dhikr.ajr * (saved.currentCount ~/ dhikr.minCount);
      final prev = earned[saved.dhikrId] ?? 0;
      if (live > prev) earned[saved.dhikrId] = live;
    }

    state = state.copyWith(progressByDhikrId: next, earnedAjrByDhikrId: earned);
  }
}
