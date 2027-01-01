import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/core/utils/enums/reciter_type.dart';
import 'package:nour/src/core/utils/islamic_tools/islamic_tools.dart';
import 'package:nour/src/core/utils/islamic_tools/quran_tool.dart';
import 'package:nour/src/features/dhikr/data/models/dhikr_model.dart';
import 'package:nour/src/features/home_widgets/data/models/home_widget_sections_model.dart';
import 'package:nour/src/features/home_widgets/data/models/home_widget_snapshot_model.dart';
import 'package:nour/src/features/home_widgets/domain/ayah_schedule_builder.dart';
import 'package:nour/src/features/home_widgets/domain/home_widget_kind.dart';
import 'package:nour/src/features/home_widgets/domain/prayer_schedule_builder.dart';
import 'package:nour/src/features/home_widgets/domain/tasbih_section_builder.dart';
import 'package:nour/src/features/home_widgets/domain/widget_update_times.dart';
import 'package:nour/src/features/mosques/data/models/mosque_prayer_day_model.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

const _active = WidgetPremiumModel(active: true, accessUntil: null, onExpiry: WidgetExpiryView.refresh);

HomeWidgetSnapshotModel _snapshot({
  WidgetPremiumModel premium = _active,
  String mosque = 'Annour',
  int sunrise = 20,
  String translation = 'With hardship comes ease.',
  int count = 16,
  int streak = 22,
}) =>
    HomeWidgetSnapshotModel(
      generatedAt: DateTime.fromMillisecondsSinceEpoch(1798278000000),
      locale: 'en',
      rtl: false,
      strings: const WidgetStringsModel({WidgetText.nextPrayer: 'Next prayer'}, dayLetters: ['M'], dayNames: ['Monday']),
      premium: premium,
      prayers: const [],
      mosque: WidgetMosqueModel(name: mosque, logoFile: 'logo.png'),
      days: [WidgetDayModel(date: '2026-12-26', dateLabel: 'Sat, 17 Rajab', sunrise: '08:$sunrise', jumua: null)],
      ayahs: [
        WidgetAyahModel(
          day: 20813,
          surah: 94,
          ayah: 6,
          reference: 'Ash-Sharh · 94:6',
          arabic: 'x',
          translation: translation,
          audioUrl: 'https://cdn.islamic.network/a.mp3',
        ),
      ],
      tasbih: WidgetTasbihModel(
        date: '2026-12-26',
        session: 's1',
        items: [
          WidgetTasbihItemModel(id: 1, arabic: 'x', name: 'SubhanAllah', target: 33, ofLabel: 'of 33', count: count),
          const WidgetTasbihItemModel(id: 2, arabic: 'y', name: 'Alhamdulilah', target: 33, ofLabel: 'of 33', count: 7),
        ],
      ),
      streak: WidgetStreakModel(
        days: streak,
        lastCounted: '2026-12-25',
        completed: const ['2026-12-23', '2026-12-25'],
        label: 'Streak days',
        labelZero: 'Streak days',
      ),
    );

Map<String, dynamic> _roundTrip(HomeWidgetSnapshotModel s) =>
    (jsonDecode(jsonEncode(s.toJson())) as Map).cast<String, dynamic>();

DhikrModel _dhikr(int id, {int min = 33, bool active = true}) => DhikrModel(
      id: id,
      arabicText: 'a$id',
      transcriptionEn: 'en$id',
      transcriptionFr: 'fr$id',
      translationEn: '',
      translationFr: '',
      minCount: min,
      ajr: 5,
      isActive: active,
    );

void main() {
  tzdata.initializeTimeZones();

  group('snapshot', () {
    test('round trip of every section', () {
      expect(HomeWidgetSnapshotModel.fromJson(_roundTrip(_snapshot())), _snapshot());
    });

    test('exact JSON of the new sections', () {
      final json = _roundTrip(_snapshot());
      expect(json['v'], 1);
      expect(json['mosque'], {'name': 'Annour', 'logoFile': 'logo.png'});
      expect(json['days'], [
        {'date': '2026-12-26', 'dateLabel': 'Sat, 17 Rajab', 'sunrise': '08:20', 'jumua': null},
      ]);
      expect((json['tasbih'] as Map).keys, ['date', 'session', 'items', 'appliedBatches']);
      expect(json['streak'], {
        'days': 22,
        'lastCounted': '2026-12-25',
        'completed': ['2026-12-23', '2026-12-25'],
        'label': 'Streak days',
        'labelZero': 'Streak days',
      });
    });

    test('a streak written before `completed` existed is still read', () {
      final json = _roundTrip(_snapshot());
      (json['streak'] as Map).remove('completed');
      final streak = HomeWidgetSnapshotModel.fromJson(json)!.streak!;
      expect((streak.days, streak.lastCounted), (22, '2026-12-25'));
      expect(streak.completed, isEmpty);
    });

    test('a document of the free version is still read', () {
      final json = _roundTrip(_snapshot())
        ..remove('mosque')
        ..remove('days')
        ..remove('ayahs')
        ..remove('tasbih')
        ..remove('streak');
      final read = HomeWidgetSnapshotModel.fromJson(json)!;
      expect((read.mosque, read.tasbih, read.streak), (null, null, null));
      expect([...read.days, ...read.ayahs], isEmpty);
    });

    test('an unreadable section does not affect the others', () {
      final read = HomeWidgetSnapshotModel.fromJson(_roundTrip(_snapshot())
        ..['tasbih'] = [1]
        ..['streak'] = {'days': 'x'})!;
      expect((read.tasbih, read.streak), (null, null));
      expect(read.ayahs, hasLength(1));
    });

    test('only the widgets whose section changed are reloaded', () {
      final base = _snapshot();
      expect(base.changedKinds(_snapshot()), isEmpty);
      expect(base.changedKinds(_snapshot(mosque: 'Other')), {HomeWidgetKind.prayer});
      expect(base.changedKinds(_snapshot(sunrise: 21)), {HomeWidgetKind.prayer});
      expect(base.changedKinds(_snapshot(translation: '…')), {HomeWidgetKind.ayah});
      expect(base.changedKinds(_snapshot(count: 17)), {HomeWidgetKind.tasbih});
      expect(base.changedKinds(_snapshot(streak: 23)), {HomeWidgetKind.streak});
      expect(base.changedKinds(_snapshot(premium: WidgetPremiumModel.inactive)), HomeWidgetKind.values.toSet());
    });

    test('the shared native cases are valid documents', () {
      final cases = jsonDecode(File('test/fixtures/home_widgets/premium_cases.json').readAsStringSync()) as List;
      for (final c in cases.cast<Map>().where((c) => c['snapshot'] != null)) {
        final json = (jsonDecode(c['snapshot'] as String) as Map).cast<String, dynamic>();
        expect(HomeWidgetSnapshotModel.fromJson(json), isNotNull, reason: c['name'] as String);
      }
    });
  });

  group('days', () {
    DateTime at(DateTime d, int h, int m) => DateTime(d.year, d.month, d.day, h, m);
    DailyPrayerTimes computed(DateTime d) => DailyPrayerTimes(
          fajr: at(d, 6, 1),
          sunrise: at(d, 8, d.day),
          dhuhr: at(d, 12, d.day),
          asr: at(d, 15, 3),
          maghrib: at(d, 17, 4),
          isha: at(d, 19, 5),
        );
    MosquePrayerDayModel mosque(DateTime d, {TimeOfDay? sunrise, TimeOfDay? jumua}) => MosquePrayerDayModel(
          mosqueId: 1,
          day: d,
          timezone: 'Europe/Paris',
          scheduled: {for (final s in PrayerSlot.values) s: TimeOfDay(hour: 6 + s.index * 3, minute: 0)},
          sunrise: sunrise,
          jumua: jumua,
        );

    List<WidgetDayModel> build(
      List<DateTime> dates, {
      DailyPrayerTimes? Function(DateTime)? computedFor,
      MosquePrayerDayModel? Function(DateTime)? mosqueDayFor,
      List<WidgetDayModel> previous = const [],
      bool mosqueKnown = true,
      bool locationKnown = true,
      List<WidgetPrayerModel>? prayers,
    }) =>
        buildWidgetDays(
          dates: dates,
          prayers: prayers ??
              buildWidgetPrayers(
                dates: dates,
                computedFor: computedFor ?? computed,
                mosqueDayFor: mosqueDayFor ?? (_) => null,
                computedOffsets: const {},
                names: const {},
              ),
          computedFor: computedFor ?? computed,
          mosqueDayFor: mosqueDayFor ?? (_) => null,
          dateLabel: (d) => 'L${d.day}',
          previous: previous,
          mosqueKnown: mosqueKnown,
          locationKnown: locationKnown,
        );

    final saturday = DateTime(2026, 12, 26); // its Friday: 1 January
    final friday = DateTime(2026, 12, 25);

    test('computed: sunrise of the day, Dhuhr of the coming Friday', () {
      final days = build([friday, saturday]);
      expect(days.map((d) => (d.date, d.sunrise, d.jumua)), [
        ('2026-12-25', '08:25', '12:25'), // Friday itself
        ('2026-12-26', '08:26', '12:01'),
      ]);
      expect(days.last.dateLabel, 'L26');
    });

    test('mosque: its own Friday and sunrise win', () {
      final days = build([saturday],
          mosqueDayFor: (d) => mosque(d,
              sunrise: const TimeOfDay(hour: 8, minute: 40),
              jumua: d.weekday == DateTime.friday ? const TimeOfDay(hour: 14, minute: 0) : null));
      expect((days.single.sunrise, days.single.jumua), ('08:40', '14:00'));
    });

    test('mosque without these times, and no location: hidden', () {
      final days = build([saturday], mosqueDayFor: mosque, computedFor: (_) => null, locationKnown: false);
      expect((days.single.sunrise, days.single.jumua), (null, null));
    });

    test('a schedule that failed to load keeps the values of the day', () {
      final dates = [saturday];
      final kept = buildWidgetPrayers(
        dates: dates,
        computedFor: computed,
        mosqueDayFor: mosque,
        computedOffsets: const {},
        names: const {},
      );
      final days = build(dates,
          prayers: kept,
          mosqueKnown: false,
          previous: const [WidgetDayModel(date: '2026-12-26', dateLabel: 'old', sunrise: '08:40', jumua: '14:00')]);
      expect(days.single, const WidgetDayModel(date: '2026-12-26', dateLabel: 'L26', sunrise: '08:40', jumua: '14:00'));
    });
  });

  group('ayahs', () {
    List<WidgetAyahModel> build(DateTime now, {String lang = 'en', List<WidgetAyahModel> previous = const []}) =>
        buildWidgetAyahs(
          now: now,
          langCode: lang,
          rtl: lang == 'ar' || lang == 'ur',
          reciter: ReciterType.defaultReciter,
          previous: previous,
        );

    test('30 UTC days, each the verse of the Daily Ayah page', () {
      // 23:30 in UTC-5 is already the next UTC day.
      final now = DateTime.parse('2026-12-26T23:30:00-05:00');
      final ayahs = build(now);
      expect(ayahs, hasLength(30));
      expect(ayahs.first.day, DateTime.utc(2026, 12, 27).millisecondsSinceEpoch ~/ 86400000);
      for (final (i, a) in ayahs.indexed) {
        final verse = QuranTool.getDailyVerse(date: DateTime.utc(2026, 12, 27 + i, 15));
        expect((a.surah, a.ayah, a.day), (verse.surahNumber, verse.verseNumber, ayahs.first.day + i));
        expect(Uri.parse(a.audioUrl!).host, 'cdn.islamic.network');
        expect(Uri.parse(a.audioUrl!).scheme, 'https');
      }
    });

    test('Arabic has no translation; right-to-left references are isolated', () {
      final now = DateTime.utc(2026, 12, 26);
      final ar = build(now, lang: 'ar').first, en = build(now).first;
      expect(ar.translation, isNull);
      expect(ar.reference, endsWith('\u2066${ar.surah}:${ar.ayah}\u2069'));
      expect(en.reference, endsWith('· ${en.surah}:${en.ayah}'));
      expect(en.translation, isNotEmpty);
    });

    test('transliterations already downloaded are kept, the next 7 days are asked', () {
      final now = DateTime.utc(2026, 12, 26);
      final first = build(now);
      expect(missingTransliterationSurahs(first), {for (final a in first.take(7)) a.surah});
      final again = build(now, previous: [first.first.withTransliteration('Fa inna')]);
      expect(again.first.transliteration, 'Fa inna');
      expect(build(now, lang: 'ar', previous: again).first.transliteration, isNull);
    });
  });

  group('tasbih', () {
    WidgetTasbihModel? build({
      List<DhikrModel>? dhikrs,
      Map<int, int>? counts,
      WidgetTasbihModel? previous,
      String today = '2026-12-26',
      String session = 's1',
    }) =>
        buildTasbihSection(
          dhikrs: dhikrs ?? [for (var i = 6; i >= 1; i--) _dhikr(i, active: i != 2)],
          counts: counts,
          today: today,
          session: session,
          langCode: 'fr',
          ofLabel: (n) => 'sur $n',
          previous: previous,
        );

    test('the first four active dhikrs by id, in the app language', () {
      final section = build(counts: {1: 5})!;
      expect(section.items.map((i) => (i.id, i.name, i.count)), [
        (1, 'fr1', 5),
        (3, 'fr3', 0),
        (4, 'fr4', 0),
        (5, 'fr5', 0),
      ]);
      expect(section.items.first.ofLabel, 'sur 33');
    });

    test('unknown counts keep the ones of today, never of another day', () {
      final before = build(counts: {1: 5})!;
      expect(build(previous: before)!.items.first.count, 5);
      expect(build(previous: before, today: '2026-12-27')!.items.first.count, 0);
      expect(build(previous: before, session: 's2')!.items.first.count, 0);
    });

    test('dhikrs not loaded: previous section, of the same session only', () {
      final before = build(counts: {1: 5})!;
      expect(build(dhikrs: const [], previous: before), before);
      expect(build(dhikrs: const [], previous: before, session: 's2'), isNull);
    });

    test('server count and batch id change together', () {
      final base = build(counts: {1: 5, 3: 2})!;
      final next = base.withServerCount(batchId: 'b1', dhikrId: 1, day: '2026-12-26', count: 9);
      expect(next.items.map((i) => i.count), [9, 2, 0, 0]);
      expect(next.appliedBatches, ['b1']);

      final late = base.withServerCount(batchId: 'b0', dhikrId: 1, day: '2026-12-25', count: 40);
      expect(late.items.map((i) => i.count), [5, 2, 0, 0], reason: "yesterday's taps don't show today");
      expect(late.appliedBatches, ['b0']);

      final tomorrow = base.withServerCount(batchId: 'b2', dhikrId: 1, day: '2026-12-27', count: 3);
      expect(tomorrow.date, '2026-12-27');
      expect(tomorrow.items.map((i) => i.count), [3, 0, 0, 0]);
    });
  });

  group('Android update times', () {
    final now = DateTime(2026, 12, 26, 15);

    test('local midnights, UTC midnights and the end of Premium', () {
      final end = DateTime(2026, 12, 28, 10);
      final times = widgetUpdateTimes(
        _snapshot(
          premium: WidgetPremiumModel(
            active: true,
            accessUntil: end.millisecondsSinceEpoch,
            onExpiry: WidgetExpiryView.locked,
          ),
        ),
        HomeWidgetKind.values.toSet(),
        now,
      );
      expect(times, hasLength(10));
      final streak = times['com.nourcommunity.nour.widgets.StreakSmallWidgetReceiver']!;
      expect(streak.take(3), [DateTime(2026, 12, 27), DateTime(2026, 12, 28), end]);
      final ayah = times['com.nourcommunity.nour.widgets.AyahLargeWidgetReceiver']!;
      expect(ayah.first.toUtc(), DateTime.utc(now.toUtc().year, now.toUtc().month, now.toUtc().day + 1));
      expect(times['com.nourcommunity.nour.widgets.PrayerMediumWidgetReceiver'], [end]);
      expect(times['com.nourcommunity.nour.widgets.PrayerSmallWidgetReceiver'], isEmpty);
    });

    test('without Premium, only the free widget is updated', () {
      final times = widgetUpdateTimes(
        _snapshot(premium: WidgetPremiumModel.inactive),
        HomeWidgetKind.values.toSet(),
        now,
      );
      expect(times.values.expand((t) => t), isEmpty);
    });
  });
}
