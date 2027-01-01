package com.nourcommunity.nour.widgets

/**
 * Content of the medium and large prayer widgets: the next prayer and the whole day it belongs to.
 * After Isha that is tomorrow, so the highlighted row is always in the list (§5.2).
 */
data class PrayerDay(
    val next: WidgetSnapshot.Prayer,
    /** The five prayers, in order. */
    val prayers: List<WidgetSnapshot.Prayer>,
    val day: WidgetSnapshot.Day?,
    /** Null when the times are computed: they are not the mosque's. */
    val mosque: WidgetSnapshot.Mosque?,
) {
  companion object {
    /** Null when fewer than five prayers are known that day → "Open Nour". */
    fun resolve(snapshot: WidgetSnapshot, next: WidgetSnapshot.Prayer): PrayerDay? {
      val date = next.day ?: return null
      val prayers = snapshot.prayers.filter { it.day == date }
      if (prayers.size != 5 || prayers.distinctBy { it.slot }.size != 5) return null
      return PrayerDay(
          next = next,
          prayers = prayers,
          day = snapshot.days.firstOrNull { it.date == date },
          mosque = if (next.computed) null else snapshot.mosque,
      )
    }
  }
}
