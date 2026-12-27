package com.nourcommunity.nour.widgets

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.AndroidRemoteViews
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.provideContent
import androidx.glance.currentState
import androidx.glance.layout.Box
import androidx.glance.layout.fillMaxSize
import es.antonborri.home_widget.HomeWidgetGlanceState
import es.antonborri.home_widget.HomeWidgetGlanceStateDefinition
import es.antonborri.home_widget.HomeWidgetGlanceWidgetReceiver

/** Next prayer, 2×2. Free: it never shows a lock or any Premium text. */
class PrayerSmallWidget : GlanceAppWidget() {
  override val stateDefinition = HomeWidgetGlanceStateDefinition()
  override val sizeMode = SizeMode.Exact

  override suspend fun provideGlance(context: Context, id: GlanceId) {
    provideContent { PrayerSmallContent() }
  }
}

class PrayerSmallWidgetReceiver : HomeWidgetGlanceWidgetReceiver<PrayerSmallWidget>() {
  override val glanceAppWidget = PrayerSmallWidget()
}

/** Resolves the state now, draws it and links it to the app (§5.6). */
@Composable
private fun PrayerSmallContent() {
  val context = LocalContext.current
  val size = LocalSize.current
  val snapshot =
      WidgetSnapshot.decode(
          currentState<HomeWidgetGlanceState>()
              .preferences
              .getString(WidgetSnapshot.STORAGE_KEY, null)
      )
  val state =
      WidgetState.resolve(
          snapshot,
          System.currentTimeMillis(),
          WidgetAccess.requiresPremium(WidgetKind.PRAYER, WidgetSize.SMALL),
      )
  val texts = WidgetTexts(context, snapshot)
  val views = WidgetViews(context, size.width.value, size.height.value)

  val remoteViews =
      when (state) {
        is WidgetState.Prayer -> views.prayer(state.prayer, texts.nextPrayer)
        // Never locked: it is free.
        WidgetState.Locked,
        WidgetState.Refresh -> views.refresh(texts.refreshTitle(WidgetKind.PRAYER), texts.refreshCta)
      }

  Box(
      modifier =
          GlanceModifier.fillMaxSize()
              .appWidgetBackground()
              .clickable(actionStartActivity(openIntent(context, WidgetLinks.PRAYER)))
  ) {
    AndroidRemoteViews(remoteViews, modifier = GlanceModifier.fillMaxSize())
  }
}
