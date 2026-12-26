import 'package:nour/src/core/utils/islamic_tools/islamic_tools.dart';
import 'package:nour/src/features/mosques/data/models/mosque_prayer_day_model.dart';

import '../data/models/home_widget_snapshot_model.dart';

/// Days covered by the snapshot, today included.
const widgetScheduleDays = 30;

/// Calendar days starting at [from]. Built from date parts, not by adding
/// 24 h, which skips or repeats a day around daylight-saving changes.
List<DateTime> widgetScheduleDates(DateTime from, {int days = widgetScheduleDays}) =>
    [for (var i = 0; i < days; i++) DateTime(from.year, from.month, from.day + i)];

/// Merges mosque and computed times into the widget rows, like
/// `PrayerTimesPresenter._recompute`: for each day the principal mosque's
/// published schedule wins, a missing or empty mosque day falls back to the
/// computed times. A day with neither is skipped.
List<WidgetPrayerModel> buildWidgetPrayers({
  required List<DateTime> dates,
  required DailyPrayerTimes? Function(DateTime date) computedFor,
  required MosquePrayerDayModel? Function(DateTime date) mosqueDayFor,
  required Map<PrayerSlot, int> computedOffsets,
  required Map<PrayerSlot, String> names,
}) {
  final rows = <WidgetPrayerModel>[];
  for (final date in dates) {
    final mosqueDay = mosqueDayFor(date);
    final useMosque = mosqueDay != null && !mosqueDay.isEmpty;
    final computed = useMosque ? null : computedFor(date);
    if (!useMosque && computed == null) continue;

    for (final slot in IslamicTools.orderedSlots) {
      final DateTime at;
      if (useMosque) {
        final time = mosqueDay.effective(slot);
        if (time == null) continue;
        at = mosqueDay.instant(time);
      } else {
        at = computed!.forSlot(slot);
      }
      rows.add(WidgetPrayerModel(
        slot: slot,
        name: names[slot] ?? '',
        at: at.millisecondsSinceEpoch,
        label: _hhmm(at),
        iqama: (useMosque ? mosqueDay.offsetFor(slot) : computedOffsets[slot]) ?? 0,
        utcOffsetMin: at.timeZoneOffset.inMinutes,
        source: useMosque ? WidgetPrayerSource.mosque : WidgetPrayerSource.computed,
      ));
    }
  }
  return rows..sort((a, b) => a.at.compareTo(b.at));
}

/// Completes [fresh] with rows of the previous snapshot for the sources that
/// could not be loaded this time (§5.4). A section is cleared only when its
/// new value is known.
///
/// Priority for the same prayer: fresh mosque > kept mosque > fresh computed >
/// kept computed.
List<WidgetPrayerModel> keepUnknownPrayers({
  required List<WidgetPrayerModel> fresh,
  required List<WidgetPrayerModel> previous,
  required bool mosqueKnown,
  required bool locationKnown,
  required Map<PrayerSlot, String> names,
  required DateTime now,
}) {
  if (mosqueKnown && locationKnown) return fresh;
  final nowMs = now.millisecondsSinceEpoch;
  Iterable<WidgetPrayerModel> kept(WidgetPrayerSource source) => previous
      .where((p) => p.source == source && p.at > nowMs)
      .map((p) => p.withName(names[p.slot] ?? p.name));

  final merged = <WidgetPrayerModel>[];
  void addAll(Iterable<WidgetPrayerModel> rows) {
    for (final row in rows) {
      if (!merged.any((m) => _samePrayer(m, row))) merged.add(row);
    }
  }

  addAll(fresh.where((p) => p.source == WidgetPrayerSource.mosque));
  if (!mosqueKnown) addAll(kept(WidgetPrayerSource.mosque));
  addAll(fresh.where((p) => p.source == WidgetPrayerSource.computed));
  if (!locationKnown) addAll(kept(WidgetPrayerSource.computed));
  return merged..sort((a, b) => a.at.compareTo(b.at));
}

/// The same slot recurs every ~24 h, so two rows closer than 12 h are one
/// prayer (robust to Isha after midnight and to timezone differences).
bool _samePrayer(WidgetPrayerModel a, WidgetPrayerModel b) =>
    a.slot == b.slot && (a.at - b.at).abs() < const Duration(hours: 12).inMilliseconds;

String _hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
