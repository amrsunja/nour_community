import 'package:nour/src/core/design_system/design_system.dart';

/// Calendar date at UTC midnight, so differences are exact whole days.
DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Last counted day, never later than [today]: after travelling west the
/// server can be one day ahead of the device.
DateTime? _last(DateTime? lastCounted, DateTime today) {
  if (lastCounted == null) return null;
  final last = _day(lastCounted);
  return last.isAfter(today) ? today : last;
}

/// Streak to display on [today]: time alone breaks it, and the stored value
/// only changes at the next activity. Native twins: `StreakState.swift`,
/// `StreakState.kt` (test/fixtures/home_widgets/streak_cases.json).
int streakOn(DateTime today, {required int days, required DateTime? lastCounted}) {
  final now = _day(today);
  final last = _last(lastCounted, now);
  if (last == null || days <= 0) return 0;
  return now.difference(last).inDays <= 1 ? days : 0;
}

/// Monday → Sunday states of the week of [today]:
/// - completed day → `validated`, or `interrupted` when the next day was skipped;
/// - past day not completed → `missed`;
/// - today → `actual` until it is completed (it never counts as skipped);
/// - later days → `upcoming`.
///
/// A day is completed when it is in [completedDays] or inside the run of [days]
/// ending at [lastCounted], so the row is still right for the current streak
/// while [completedDays] is loading.
///
/// The home-screen widgets only receive the current run, so their week has no
/// `interrupted` day (`week` in streak_cases.json covers them, not this).
List<UIStreakDayState> streakWeek(
  DateTime today, {
  required int days,
  required DateTime? lastCounted,
  Iterable<DateTime> completedDays = const [],
}) {
  final now = _day(today);
  final last = _last(lastCounted, now);
  final completed = completedDays.map(_day).toSet();
  final todayIndex = now.weekday - 1; // 0 = Monday

  bool isCompleted(DateTime day) =>
      completed.contains(day) ||
      (last != null && days > 0 && !day.isAfter(last) && last.difference(day).inDays < days);

  return List.generate(7, (i) {
    if (i > todayIndex) return UIStreakDayState.upcoming;
    final day = DateTime.utc(now.year, now.month, now.day - todayIndex + i);
    if (!isCompleted(day)) {
      return i == todayIndex ? UIStreakDayState.actual : UIStreakDayState.missed;
    }
    final next = DateTime.utc(day.year, day.month, day.day + 1);
    final nextSkipped = next.isBefore(now) && !isCompleted(next);
    return nextSkipped ? UIStreakDayState.interrupted : UIStreakDayState.validated;
  });
}
