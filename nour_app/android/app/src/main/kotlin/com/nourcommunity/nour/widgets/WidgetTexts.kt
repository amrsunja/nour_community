package com.nourcommunity.nour.widgets

import android.content.Context
import androidx.annotation.StringRes
import com.nourcommunity.nour.R

/**
 * Texts of a widget: the app's language when a snapshot exists, otherwise the device's (nothing
 * written yet, just after installation).
 */
class WidgetTexts(private val context: Context, private val snapshot: WidgetSnapshot?) {
  private fun text(name: String, @StringRes fallback: Int): String =
      snapshot?.strings?.get(name)?.takeIf { it.isNotEmpty() } ?: context.getString(fallback)

  val rtl: Boolean
    get() =
        snapshot?.rtl
            ?: (context.resources.configuration.layoutDirection == android.view.View.LAYOUT_DIRECTION_RTL)

  val nextPrayer get() = text("nextPrayer", R.string.widget_next_prayer)
  val sunrise get() = text("sunrise", R.string.widget_sunrise)
  val jumua get() = text("jumua", R.string.widget_jumua)
  val ayahTitle get() = text("ayahTitle", R.string.widget_ayah_title)
  val readAyah get() = text("readAyah", R.string.widget_read_ayah)
  val tasbihTitle get() = text("tasbihTitle", R.string.widget_tasbih_title)
  val streakTitle get() = text("streakTitle", R.string.widget_streak_title)
  val weekTitle get() = text("weekTitle", R.string.widget_week_title)
  val mashallah get() = text("mashallah", R.string.widget_mashallah)
  val relight get() = text("relight", R.string.widget_relight)
  val addOne get() = text("addOne", R.string.widget_add_one)
  val nextDhikr get() = text("nextDhikr", R.string.widget_next_dhikr)
  val playAyah get() = text("playAyah", R.string.widget_play_ayah)
  val pauseAyah get() = text("pauseAyah", R.string.widget_pause_ayah)
  val audioUnavailable get() = text("audioUnavailable", R.string.widget_audio_unavailable)
  val showTranslation get() = text("showTranslation", R.string.widget_show_translation)
  val showTransliteration get() = text("showTransliteration", R.string.widget_show_transliteration)
  val unlockCta get() = text("unlockCta", R.string.widget_unlock_cta)
  val refreshCta get() = text("refreshCta", R.string.widget_refresh_cta)

  /** What the locked widget is about. */
  fun unlockTitle(kind: WidgetKind): String =
      when (kind) {
        WidgetKind.PRAYER -> text("unlockTitle", R.string.widget_unlock_title)
        WidgetKind.AYAH -> ayahTitle
        WidgetKind.TASBIH -> tasbihTitle
        WidgetKind.STREAK -> streakTitle
      }

  fun refreshTitle(kind: WidgetKind): String =
      if (kind == WidgetKind.PRAYER) text("refreshTitle", R.string.widget_refresh_title)
      else text("refreshOtherTitle", R.string.widget_refresh_other_title)

  val dayLetters: List<String>
    get() = snapshot?.dayLetters?.takeIf { it.size == 7 } ?: List(7) { "" }

  val dayNames: List<String>
    get() = snapshot?.dayNames?.takeIf { it.size == 7 } ?: List(7) { "" }

  fun day(state: StreakState.DayState): String =
      when (state) {
        StreakState.DayState.VALIDATED,
        StreakState.DayState.INTERRUPTED -> text("dayDone", R.string.widget_day_done)
        StreakState.DayState.MISSED -> text("dayMissed", R.string.widget_day_missed)
        StreakState.DayState.ACTUAL -> text("dayToday", R.string.widget_day_today)
        StreakState.DayState.UPCOMING -> text("dayUpcoming", R.string.widget_day_upcoming)
      }
}
