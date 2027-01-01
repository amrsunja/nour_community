import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';

import '../../data/dua_wall_repo.dart';
import '../../data/models/dua_wall_my_dua_model.dart';
import 'dua_wall_feed_provider.dart';

class DuaWallMineState extends Equatable {
  const DuaWallMineState({
    this.items = const [],
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.failed = false,
    this.isOffline = false,
    this.busyId,
  });

  final List<DuaWallMyDuaModel> items;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final bool failed;
  final bool isOffline;

  /// Dua being deleted (spinner on its Delete button).
  final String? busyId;

  DuaWallMineState copyWith({
    List<DuaWallMyDuaModel>? items,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    bool? failed,
    bool? isOffline,
    String? busyId,
    bool clearBusy = false,
  }) => DuaWallMineState(
    items: items ?? this.items,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    hasMore: hasMore ?? this.hasMore,
    failed: failed ?? this.failed,
    isOffline: isOffline ?? this.isOffline,
    busyId: clearBusy ? null : busyId ?? this.busyId,
  );

  @override
  List<Object?> get props => [items, isLoading, isLoadingMore, hasMore, failed, isOffline, busyId];
}

final duaWallMineProvider = StateNotifierProvider.autoDispose<DuaWallMinePresenter, DuaWallMineState>((ref) {
  return DuaWallMinePresenter(ref: ref, repo: ref.read(duaWallRepoProvider))..load();
});

/// "My duas": history, Ameen count, edit and delete.
class DuaWallMinePresenter extends Presenter<DuaWallMineState> {
  DuaWallMinePresenter({required this.ref, required this.repo}) : super(const DuaWallMineState());

  final Ref ref;
  final DuaWallRepo repo;

  static const _pageSize = 20;

  Future<void> load() async {
    state = state.copyWith(isLoading: state.items.isEmpty, failed: false);
    final res = await repo.myDuas(limit: _pageSize);
    if (!mounted) return;
    res.when(
      (list) =>
          state = state.copyWith(items: list, isLoading: false, hasMore: list.length == _pageSize, isOffline: false),
      (failure) {
        final offline = isDuaWallOfflineFailure(failure);
        state = state.copyWith(isLoading: false, failed: !offline && state.items.isEmpty, isOffline: offline);
      },
    );
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore || state.items.isEmpty) return;
    state = state.copyWith(isLoadingMore: true);
    final res = await repo.myDuas(after: state.items.last, limit: _pageSize);
    if (!mounted) return;
    res.when(
      (list) => state = state.copyWith(
        items: [...state.items, ...list],
        isLoadingMore: false,
        hasMore: list.length == _pageSize,
      ),
      (failure) => state = state.copyWith(isLoadingMore: false, isOffline: isDuaWallOfflineFailure(failure)),
    );
  }

  void replace(DuaWallMyDuaModel dua) {
    state = state.copyWith(items: [for (final d in state.items) d.id == dua.id ? dua : d]);
  }

  Future<bool> delete(String id) async {
    state = state.copyWith(busyId: id);
    final res = await repo.delete(id);
    if (!mounted) return false;
    return res.when(
      (_) {
        unawaited(ref.read(analyticsRepoProvider).trackDuaWall(AnalyticsEvents.duaWallDeleted));
        state = state.copyWith(items: [...state.items]..removeWhere((d) => d.id == id), clearBusy: true);
        return true;
      },
      (failure) {
        state = state.copyWith(clearBusy: true);
        ref.read(appEventProvider).send(ShowErrorEvent(failure));
        return false;
      },
    );
  }
}
