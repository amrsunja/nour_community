import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/features/profile/data/models/profile_model.dart';
import 'package:nour/src/features/profile/domain/streak_week.dart';

void main() {
  // The same cases run in Swift and Kotlin.
  final cases = jsonDecode(File('test/fixtures/home_widgets/streak_cases.json').readAsStringSync()) as List;
  for (final raw in cases) {
    final c = (raw as Map).cast<String, dynamic>();
    test('streak: ${c['name']}', () {
      final today = DateTime.parse(c['today'] as String).add(const Duration(hours: 13));
      final last = DateTime.tryParse(c['lastCounted'] as String? ?? '');
      final days = c['days'] as int;
      expect(streakOn(today, days: days, lastCounted: last), c['streak']);
      // The native widgets have no `interrupted` day: it is `validated` there.
      final week = streakWeek(today, days: days, lastCounted: last)
          .map((d) => d == UIStreakDayState.interrupted ? UIStreakDayState.validated : d);
      expect([for (final d in week) d.name], c['week']);
    });
  }

  group('streakWeek with the completed days', () {
    // Monday 2026-12-21 → Sunday 2026-12-27.
    DateTime dec(int day) => DateTime(2026, 12, day, 13);
    const completed = UIStreakDayState.validated;
    const interrupted = UIStreakDayState.interrupted;
    const missed = UIStreakDayState.missed;
    const today = UIStreakDayState.actual;
    const later = UIStreakDayState.upcoming;

    test('completed, skipped, completed today', () {
      expect(
        streakWeek(dec(25), days: 1, lastCounted: dec(25), completedDays: [dec(23), dec(25)]),
        [missed, missed, interrupted, missed, completed, later, later],
      );
    });

    test('same week, today not completed yet', () {
      expect(
        streakWeek(dec(25), days: 1, lastCounted: dec(23), completedDays: [dec(23)]),
        [missed, missed, interrupted, missed, today, later, later],
      );
    });

    test('yesterday stays green until today is over', () {
      expect(
        streakWeek(dec(24), days: 1, lastCounted: dec(23), completedDays: [dec(23)]),
        [missed, missed, completed, today, later, later, later],
      );
    });

    test('only the last day before the skipped one is interrupted', () {
      expect(
        streakWeek(dec(27), days: 2, lastCounted: dec(27), completedDays: [for (final d in [21, 22, 23, 26, 27]) dec(d)]),
        [completed, completed, interrupted, missed, missed, completed, completed],
      );
    });
  });

  group('ProfileModel.streakDays', () {
    Map<String, dynamic> row(Map<String, dynamic> extra) => {
          'id': 'u',
          'onboarding_completed': true,
          'last_onboarding_screen': 0,
          'daily_practice_time': 5,
          'current_streak': 7,
          'earned_ajr_count': 0,
          ...extra,
        };

    test('is read from the server', () {
      final p = ProfileModel.fromJson(row({'streak_days': 104}));
      expect((p.currentStreak, p.streakDays), (7, 104));
      expect(p.copyWith(name: 'x').streakDays, 104);
      expect(p == ProfileModel.fromJson(row({'streak_days': 105})), isFalse);
    });

    test('falls back to the capped value before the migration', () {
      expect(ProfileModel.fromJson(row({})).streakDays, 7);
    });
  });
}
