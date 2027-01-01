import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/core/utils/islamic_tools/islamic_tools.dart';
import 'package:nour/src/features/home_widgets/data/models/home_widget_snapshot_model.dart';
import 'package:nour/src/features/home_widgets/domain/prayer_schedule_builder.dart';
import 'package:nour/src/features/mosques/data/models/mosque_prayer_day_model.dart';
import 'package:nour/src/features/tools/data/models/prayer_settings_model.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const names = {
  PrayerSlot.fajr: 'Fajr',
  PrayerSlot.dhuhr: 'Dhuhr',
  PrayerSlot.asr: 'Asr',
  PrayerSlot.maghrib: 'Maghrib',
  PrayerSlot.isha: 'Isha',
};

void main() {
  tzdata.initializeTimeZones();
  final paris = tz.getLocation('Europe/Paris');

  DailyPrayerTimes computed(DateTime d) {
    DateTime at(int h, int m) => tz.TZDateTime(paris, d.year, d.month, d.day, h, m);
    return DailyPrayerTimes(
      fajr: at(6, 1),
      sunrise: at(8, 0),
      dhuhr: at(13, 2),
      asr: at(15, 3),
      maghrib: at(17, 4),
      isha: at(19, 5),
    );
  }

  MosquePrayerDayModel mosque(DateTime d, {String timezone = 'Europe/Paris', Map<PrayerSlot, TimeOfDay> overrides = const {}}) =>
      MosquePrayerDayModel(
        mosqueId: 1,
        day: d,
        timezone: timezone,
        scheduled: const {
          PrayerSlot.fajr: TimeOfDay(hour: 6, minute: 30),
          PrayerSlot.dhuhr: TimeOfDay(hour: 13, minute: 30),
          PrayerSlot.asr: TimeOfDay(hour: 15, minute: 30),
          PrayerSlot.maghrib: TimeOfDay(hour: 17, minute: 30),
          PrayerSlot.isha: TimeOfDay(hour: 19, minute: 30),
        },
        overrides: overrides,
        iqamaOffsets: const {PrayerSlot.fajr: 20, PrayerSlot.maghrib: 5},
      );

  List<WidgetPrayerModel> build(
    List<DateTime> dates, {
    DailyPrayerTimes? Function(DateTime)? computedFor,
    MosquePrayerDayModel? Function(DateTime)? mosqueDayFor,
  }) =>
      buildWidgetPrayers(
        dates: dates,
        computedFor: computedFor ?? computed,
        mosqueDayFor: mosqueDayFor ?? (_) => null,
        computedOffsets: PrayerSettingsModel.displayOffsets,
        names: names,
      );

  test('30 calendar days across a month end and a daylight-saving change', () {
    // Europe/Paris springs forward on 28 March 2027.
    final dates = widgetScheduleDates(DateTime(2027, 3, 15, 23, 45));
    expect(dates, hasLength(30));
    expect(dates.first, DateTime(2027, 3, 15));
    expect(dates.last, DateTime(2027, 4, 13));
    expect(dates.toSet(), hasLength(30));

    final rows = build(dates);
    expect(rows, hasLength(150));
    WidgetPrayerModel fajrOf(int day) => rows.singleWhere(
        (r) => r.slot == PrayerSlot.fajr && r.at == tz.TZDateTime(paris, 2027, 3, day, 6, 1).millisecondsSinceEpoch);
    expect(fajrOf(27).utcOffsetMin, 60);
    expect(fajrOf(28).utcOffsetMin, 120);
    expect(fajrOf(28).label, '06:01');
  });

  test('computed rows use the display offsets', () {
    final rows = build([DateTime(2027, 1, 1)]);
    expect(rows.map((r) => r.label), ['06:01', '13:02', '15:03', '17:04', '19:05']);
    expect(rows.map((r) => r.iqama), [10, 10, 10, 0, 10]);
    expect(rows.map((r) => r.source).toSet(), {WidgetPrayerSource.computed});
  });

  test('mosque day wins, with its overrides, offsets and own timezone', () {
    final rows = build(
      [DateTime(2027, 1, 1)],
      mosqueDayFor: (d) => mosque(d, timezone: 'Europe/London', overrides: const {PrayerSlot.asr: TimeOfDay(hour: 15, minute: 45)}),
    );
    expect(rows.map((r) => r.label), ['06:30', '13:30', '15:45', '17:30', '19:30']);
    expect(rows.first.iqama, 20);
    expect(rows[3].iqama, 5);
    expect(rows.first.utcOffsetMin, 0);
    expect(rows.first.at, DateTime.utc(2027, 1, 1, 6, 30).millisecondsSinceEpoch);
    expect(rows.map((r) => r.source).toSet(), {WidgetPrayerSource.mosque});
  });

  test('a missing or empty mosque day falls back to computed', () {
    final days = [DateTime(2027, 1, 1), DateTime(2027, 1, 2), DateTime(2027, 1, 3)];
    final rows = build(days, mosqueDayFor: (d) => switch (d.day) {
          1 => mosque(d),
          2 => MosquePrayerDayModel.empty(mosqueId: 1, day: d, timezone: 'Europe/Paris'),
          _ => null,
        });
    expect(rows, hasLength(15));
    expect(rows.where((r) => r.source == WidgetPrayerSource.mosque), hasLength(5));
    expect(rows[5].label, '06:01');
  });

  test('mosque days are kept without any location', () {
    final rows = build(
      [DateTime(2027, 1, 1), DateTime(2027, 1, 2)],
      computedFor: (_) => null,
      mosqueDayFor: (d) => d.day == 1 ? mosque(d) : null,
    );
    expect(rows, hasLength(5));
  });

  test('rows are sorted by instant', () {
    final rows = build([DateTime(2027, 1, 2), DateTime(2027, 1, 1)]);
    expect(rows.map((r) => r.at), orderedEquals([...rows.map((r) => r.at)]..sort()));
  });

  group('keepUnknownPrayers', () {
    final dates = [DateTime(2027, 1, 1), DateTime(2027, 1, 2)];
    final now = tz.TZDateTime(paris, 2027, 1, 1, 14);
    final mosqueRows = build(dates, mosqueDayFor: mosque);
    final computedRows = build(dates);

    List<WidgetPrayerModel> keep(List<WidgetPrayerModel> fresh, List<WidgetPrayerModel> previous,
            {bool mosqueKnown = true, bool locationKnown = true, Map<PrayerSlot, String> newNames = names}) =>
        keepUnknownPrayers(
          fresh: fresh,
          previous: previous,
          mosqueKnown: mosqueKnown,
          locationKnown: locationKnown,
          names: newNames,
          now: now,
        );

    test('known sources replace everything', () {
      expect(keep(computedRows, mosqueRows), computedRows);
    });

    test('failed mosque load keeps its future rows over computed ones', () {
      final rows = keep(computedRows, mosqueRows, mosqueKnown: false);
      expect(rows, hasLength(10));
      // Fajr and Dhuhr of today have passed: computed rows there are harmless.
      expect(rows.take(2).map((r) => r.source).toSet(), {WidgetPrayerSource.computed});
      expect(rows.skip(2).map((r) => r.source).toSet(), {WidgetPrayerSource.mosque});
    });

    test('no location keeps the previous computed rows', () {
      final rows = keep(const [], computedRows, locationKnown: false);
      expect(rows, computedRows.where((r) => r.at > now.millisecondsSinceEpoch));
    });

    test('mosque removed while no location: its rows are not kept', () {
      expect(keep(const [], mosqueRows, locationKnown: false), isEmpty);
    });

    test('kept rows take the current language', () {
      final rows = keep(const [], computedRows, locationKnown: false, newNames: {...names, PrayerSlot.asr: 'العصر'});
      expect(rows.first.name, 'العصر');
    });
  });
}
