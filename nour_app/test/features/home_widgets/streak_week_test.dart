import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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
      final completed = [for (final d in c['completed'] as List? ?? const []) DateTime.parse(d as String)];
      final week = streakWeek(today, days: days, lastCounted: last, completedDays: completed);
      expect([for (final d in week) d.name], c['week']);
    });
  }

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
