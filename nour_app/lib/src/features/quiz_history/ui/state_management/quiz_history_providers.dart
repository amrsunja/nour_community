import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/typedefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/quiz_history_models.dart';
import '../../data/quiz_history_repo.dart';

bool isQhOfflineFailure(Failure f) => f is ServerFailure && f.exception.type == ServerExceptionType.noInternet;

ApiErrorKey? qhErrorKey(Failure f) => f is ServerFailure ? f.exception.messageKey : null;

// ─── Universes ───────────────────────────────────────────────────────────────

class QhUniversesState extends Equatable {
  const QhUniversesState({
    this.items = const [],
    this.isLoading = true,
    this.failed = false,
    this.isOffline = false,
  });

  final List<QhUniverse> items;
  final bool isLoading;
  final bool failed;
  final bool isOffline;

  QhUniversesState copyWith({List<QhUniverse>? items, bool? isLoading, bool? failed, bool? isOffline}) =>
      QhUniversesState(
        items: items ?? this.items,
        isLoading: isLoading ?? this.isLoading,
        failed: failed ?? this.failed,
        isOffline: isOffline ?? this.isOffline,
      );

  @override
  List<Object?> get props => [items, isLoading, failed, isOffline];
}

final qhUniversesProvider = StateNotifierProvider.autoDispose<QhUniversesPresenter, QhUniversesState>((ref) {
  return QhUniversesPresenter(repo: ref.read(quizHistoryRepoProvider))..load();
});

class QhUniversesPresenter extends Presenter<QhUniversesState> {
  QhUniversesPresenter({required this.repo}) : super(const QhUniversesState());

  final QuizHistoryRepo repo;

  Future<void> load() async {
    state = state.copyWith(isLoading: state.items.isEmpty, failed: false, isOffline: false);
    final res = await repo.universes();
    if (!mounted) return;
    res.when(
      (list) => state = state.copyWith(items: list, isLoading: false),
      (failure) {
        final offline = isQhOfflineFailure(failure);
        state = state.copyWith(isLoading: false, failed: !offline, isOffline: offline);
      },
    );
  }
}

// ─── Map ─────────────────────────────────────────────────────────────────────

class QhMapState extends Equatable {
  const QhMapState({
    this.map,
    this.isLoading = true,
    this.failed = false,
    this.isOffline = false,
    this.startingLevelId,
  });

  final QhMap? map;
  final bool isLoading;
  final bool failed;
  final bool isOffline;

  /// Level whose Begin button is waiting for fn_qh_start_level.
  final int? startingLevelId;

  QhMapState copyWith({
    QhMap? map,
    bool? isLoading,
    bool? failed,
    bool? isOffline,
    int? startingLevelId,
    bool clearStarting = false,
  }) => QhMapState(
    map: map ?? this.map,
    isLoading: isLoading ?? this.isLoading,
    failed: failed ?? this.failed,
    isOffline: isOffline ?? this.isOffline,
    startingLevelId: clearStarting ? null : startingLevelId ?? this.startingLevelId,
  );

  @override
  List<Object?> get props => [map, isLoading, failed, isOffline, startingLevelId];
}

final qhMapProvider = StateNotifierProvider.autoDispose.family<QhMapPresenter, QhMapState, String>((ref, universeId) {
  return QhMapPresenter(universeId: universeId, repo: ref.read(quizHistoryRepoProvider))..load();
});

class QhMapPresenter extends Presenter<QhMapState> {
  QhMapPresenter({required this.universeId, required this.repo}) : super(const QhMapState());

  final String universeId;
  final QuizHistoryRepo repo;

  Future<void> load() async {
    state = state.copyWith(isLoading: state.map == null, failed: false, isOffline: false);
    final res = await repo.map(universeId);
    if (!mounted) return;
    res.when(
      (map) => state = state.copyWith(map: map, isLoading: false),
      (failure) {
        final offline = isQhOfflineFailure(failure);
        state = state.copyWith(isLoading: false, failed: !offline && state.map == null, isOffline: offline);
      },
    );
  }

  Future<void> refreshEnergy() async {
    final res = await repo.energy();
    if (!mounted) return;
    res.when((e) {
      final map = state.map;
      if (map != null) state = state.copyWith(map: map.copyWith(energy: e));
    }, (_) {});
  }

  /// Starts (or resumes) [level]. The server checks unlock, Premium and
  /// energy; the failure tells the page which sheet to show.
  Future<SuccessOrError<QhAttempt>> start(QhLevel level) async {
    state = state.copyWith(startingLevelId: level.id);
    final res = await repo.startLevel(level.id);
    if (!mounted) return res;
    state = state.copyWith(clearStarting: true);
    res.when((attempt) {
      final map = state.map;
      if (map != null && attempt.energy != null) state = state.copyWith(map: map.copyWith(energy: attempt.energy));
    }, (failure) {
      if (qhErrorKey(failure) == ApiErrorKey.qhNoEnergy) unawaited(refreshEnergy());
    });
    return res;
  }
}

// ─── Local memory of the map (intro seen, clouds already parted) ─────────────

/// What this device already showed: the intro scroll, and up to which level
/// the clouds were parted (so newly revealed levels get the animation once).
class QhMapMemory {
  static String _introKey(String u) => 'qh_intro_seen_$u';
  static String _revealKey(String u) => 'qh_reveal_shown_$u';

  static Future<bool> introSeen(String universe) async =>
      (await SharedPreferences.getInstance()).getBool(_introKey(universe)) ?? false;

  static Future<void> setIntroSeen(String universe) async =>
      (await SharedPreferences.getInstance()).setBool(_introKey(universe), true);

  static Future<int?> revealShown(String universe) async =>
      (await SharedPreferences.getInstance()).getInt(_revealKey(universe));

  static Future<void> setRevealShown(String universe, int value) async =>
      (await SharedPreferences.getInstance()).setInt(_revealKey(universe), value);
}
