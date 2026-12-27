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

/// Monday → Sunday states of the week of [today]. A day is validated when it
/// falls inside the run of [days] ending at [lastCounted]; other past days are
/// missed, today is `actual` until it is counted, later days are upcoming.
List<UIStreakDayState> streakWeek(DateTime today, {required int days, required DateTime? lastCounted}) {
  final now = _day(today);
  final last = _last(lastCounted, now);
  final todayIndex = now.weekday - 1; // 0 = Monday

  return List.generate(7, (i) {
    if (i > todayIndex) return UIStreakDayState.upcoming;
    final day = DateTime.utc(now.year, now.month, now.day - todayIndex + i);
    final validated = last != null && days > 0 && !day.isAfter(last) && last.difference(day).inDays < days;
    if (validated) return UIStreakDayState.validated;
    return i == todayIndex ? UIStreakDayState.actual : UIStreakDayState.missed;
  });
}
