package com.nourcommunity.nour.widgets

import java.time.LocalDate
import java.time.ZoneId

/**
 * Moments at which a widget changes by itself (§4.3). Dart schedules the same ones at each sync
 * (`widget_update_times.dart`); this one runs when the clock or the timezone changes with the app
 * closed.
 */
object WidgetTimes {
  /** Days covered by the midnight updates, like the prayer schedule. */
  private const val MIDNIGHTS = 30L

  fun of(
      kind: WidgetKind,
      size: WidgetSize,
      snapshot: WidgetSnapshot?,
      now: Long,
      zone: ZoneId = ZoneId.systemDefault(),
  ): List<Long> {
    if (snapshot == null) return emptyList()
    val premium = snapshot.premium
    val gated = WidgetAccess.requiresPremium(kind, size)
    if (gated && premium?.active != true) return emptyList()
    val times =
        when (kind) {
          WidgetKind.PRAYER -> snapshot.prayers.map { it.at }
          WidgetKind.AYAH ->
              (1..snapshot.ayahs.size).map { (LocalDay.utcDay(now) + it) * LocalDay.DAY_MS }
          // From calendar dates: a day can last 23 or 25 hours.
          else -> {
            val today = LocalDate.ofEpochDay(LocalDay.of(now, zone).number)
            (1..MIDNIGHTS).map { today.plusDays(it).atStartOfDay(zone).toInstant().toEpochMilli() }
          }
        }
    return (times + listOfNotNull(if (gated) premium?.accessUntil else null)).filter { it > now }.sorted()
  }
}
