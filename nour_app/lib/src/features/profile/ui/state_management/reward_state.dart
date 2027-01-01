import 'package:equatable/equatable.dart';

import '../../data/models/reward_models.dart';

/// Hand-written immutable state (no freezed codegen) holding the latest
/// realtime `daily_activity` snapshot: today's row and the completed days.
/// Reward delivery itself is done through single events, not state.
class RewardState extends Equatable {
  final DailyActivityModel? activity;

  /// Dates of the days counted for the streak, for the week rows. Null until
  /// the first snapshot.
  final List<DateTime>? completedDays;

  const RewardState({this.activity, this.completedDays});

  RewardState copyWith({
    DailyActivityModel? activity,
    List<DateTime>? completedDays,
  }) =>
      RewardState(
        activity: activity ?? this.activity,
        completedDays: completedDays ?? this.completedDays,
      );

  @override
  List<Object?> get props => [activity, completedDays];
}
