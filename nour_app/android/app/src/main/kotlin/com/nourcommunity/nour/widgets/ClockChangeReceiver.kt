package com.nourcommunity.nour.widgets

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import es.antonborri.home_widget.HomeWidgetScheduler

/**
 * Redraws the widgets when the clock or the timezone changes: countdowns depend on the clock, the
 * "location out of date" check, the streak and the tasbih day on the timezone (§7.3).
 */
class ClockChangeReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    if (intent.action != Intent.ACTION_TIMEZONE_CHANGED && intent.action != Intent.ACTION_TIME_CHANGED) {
      return
    }
    val snapshot = storedSnapshot(context)
    val now = System.currentTimeMillis()
    for ((receiver, widget) in widgetReceivers) {
      // Midnights moved, and updates already dropped as "past" are needed again when the clock
      // went back.
      HomeWidgetScheduler.schedule(
          context, receiver.name, WidgetTimes.of(widget.first, widget.second, snapshot, now))
      redraw(context, receiver)
    }
  }
}
