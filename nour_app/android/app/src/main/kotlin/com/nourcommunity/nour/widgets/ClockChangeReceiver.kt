package com.nourcommunity.nour.widgets

import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetScheduler

/**
 * Redraws the widgets when the clock or the timezone changes: the countdown base depends on the
 * clock and the "location out of date" check on the timezone (§7.3).
 */
class ClockChangeReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    if (intent.action != Intent.ACTION_TIMEZONE_CHANGED && intent.action != Intent.ACTION_TIME_CHANGED) {
      return
    }
    val receiver = PrayerSmallWidgetReceiver::class.java
    val ids = AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, receiver))
    if (ids.isEmpty()) return

    // Updates already dropped as "past" are needed again when the clock went back.
    val snapshot =
        WidgetSnapshot.decode(
            HomeWidgetPlugin.getData(context).getString(WidgetSnapshot.STORAGE_KEY, null)
        )
    HomeWidgetScheduler.schedule(context, receiver.name, snapshot?.prayers.orEmpty().map { it.at })

    context.sendBroadcast(
        Intent(context, receiver)
            .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
    )
  }
}
