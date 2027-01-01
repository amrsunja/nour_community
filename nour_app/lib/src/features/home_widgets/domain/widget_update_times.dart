import '../data/models/home_widget_snapshot_model.dart';
import 'home_widget_kind.dart';

/// Days covered by the midnight updates, like the prayer schedule.
const _midnights = 30;

/// Moments at which each Android widget changes by itself, with the app closed
/// (docs/HOME_PREMIUM_WIDGETS_IMPLEMENTATION.md §4.3). Premium sizes have
/// nothing to update without Premium: an empty list cancels their alarms.
Map<String, List<DateTime>> widgetUpdateTimes(
  HomeWidgetSnapshotModel snapshot,
  Set<HomeWidgetKind> kinds,
  DateTime now,
) {
  final premium = snapshot.premium;
  final accessUntil = premium?.accessUntil;
  final end = accessUntil == null ? null : DateTime.fromMillisecondsSinceEpoch(accessUntil);

  List<DateTime> withEnd(List<DateTime> times) {
    if (premium == null || !premium.active) return const [];
    return [...times, if (end != null && end.isAfter(now)) end]..sort();
  }

  final prayers = [for (final p in snapshot.prayers) DateTime.fromMillisecondsSinceEpoch(p.at)];
  return {
    for (final kind in kinds)
      for (final receiver in kind.androidReceivers)
        receiver: switch (kind) {
          // The small prayer widget is free: no Premium date.
          HomeWidgetKind.prayer => receiver.endsWith('.PrayerSmallWidgetReceiver') ? prayers : withEnd(prayers),
          HomeWidgetKind.ayah => withEnd([
              for (var i = 1; i <= snapshot.ayahs.length; i++)
                DateTime.utc(now.toUtc().year, now.toUtc().month, now.toUtc().day + i).toLocal(),
            ]),
          // Built from calendar dates, so a daylight-saving change is right.
          HomeWidgetKind.tasbih || HomeWidgetKind.streak => withEnd([
              for (var i = 1; i <= _midnights; i++) DateTime(now.year, now.month, now.day + i),
            ]),
        },
  };
}
