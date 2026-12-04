import 'package:equatable/equatable.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';

import '../../data/family_repo.dart';
import '../../data/models/family_leaderboard_entry_model.dart';

class FamilyLeaderboardState extends Equatable {
  const FamilyLeaderboardState({
    this.period = FamilyLeaderboardPeriod.week,
    this.entries = const {},
    this.isLoading = false,
    this.failed = false,
  });

  final FamilyLeaderboardPeriod period;

  /// Cached per period so switching tabs is instant after the first load.
  final Map<FamilyLeaderboardPeriod, List<FamilyLeaderboardEntryModel>> entries;
  final bool isLoading;
  final bool failed;

  List<FamilyLeaderboardEntryModel>? get current => entries[period];

  FamilyLeaderboardState copyWith({
    FamilyLeaderboardPeriod? period,
    Map<FamilyLeaderboardPeriod, List<FamilyLeaderboardEntryModel>>? entries,
    bool? isLoading,
    bool? failed,
  }) =>
      FamilyLeaderboardState(
        period: period ?? this.period,
        entries: entries ?? this.entries,
        isLoading: isLoading ?? this.isLoading,
        failed: failed ?? this.failed,
      );

  @override
  List<Object?> get props => [period, entries, isLoading, failed];
}

final familyLeaderboardProvider =
    StateNotifierProvider.autoDispose<FamilyLeaderboardPresenter, FamilyLeaderboardState>((ref) {
  return FamilyLeaderboardPresenter(ref: ref, repo: ref.read(familyRepoProvider));
});

/// Top 5 by ajr, inside the family only (D9).
class FamilyLeaderboardPresenter extends Presenter<FamilyLeaderboardState> {
  FamilyLeaderboardPresenter({required this.ref, required this.repo}) : super(const FamilyLeaderboardState());

  final Ref ref;
  final FamilyRepo repo;

  Future<void> load({bool force = false}) async {
    final period = state.period;
    if (!force && state.entries.containsKey(period)) return;
    state = state.copyWith(isLoading: true, failed: false);
    final res = await repo.leaderboard(period);
    if (!mounted) return;
    res.when(
      (list) => state = state.copyWith(
        entries: {...state.entries, period: list},
        isLoading: false,
      ),
      (_) => state = state.copyWith(isLoading: false, failed: true),
    );
  }

  Future<void> setPeriod(FamilyLeaderboardPeriod period) async {
    if (period == state.period) return;
    state = state.copyWith(period: period, failed: false);
    ref.read(analyticsRepoProvider).trackFamily(
      AnalyticsEvents.familyLeaderboardPeriodChanged,
      {'period': period.name},
    );
    await load();
  }

  /// Pull-to-refresh / 60 s poll: refresh the visible period, drop the others.
  Future<void> refresh() async {
    state = state.copyWith(entries: {});
    await load(force: true);
  }
}
