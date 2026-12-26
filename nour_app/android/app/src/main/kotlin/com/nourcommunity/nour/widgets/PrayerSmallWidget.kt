package com.nourcommunity.nour.widgets

import android.content.Context
import android.content.Intent
import android.net.Uri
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
import com.nourcommunity.nour.MainActivity
import com.nourcommunity.nour.R
import es.antonborri.home_widget.HomeWidgetGlanceState
import es.antonborri.home_widget.HomeWidgetGlanceStateDefinition
import es.antonborri.home_widget.HomeWidgetGlanceWidgetReceiver

/** Next prayer, 2×2. Free: it never shows a lock or any Premium text. */
class PrayerSmallWidget : GlanceAppWidget() {
  override val stateDefinition = HomeWidgetGlanceStateDefinition()
  override val sizeMode = SizeMode.Exact

  override suspend fun provideGlance(context: Context, id: GlanceId) {
    provideContent { PrayerWidgetContent(requiresPremium = false) }
  }
}

class PrayerSmallWidgetReceiver : HomeWidgetGlanceWidgetReceiver<PrayerSmallWidget>() {
  override val glanceAppWidget = PrayerSmallWidget()
}

/** Resolves the state now, draws it and links it to the app (§5.6). */
@Composable
fun PrayerWidgetContent(requiresPremium: Boolean) {
  val context = LocalContext.current
  val size = LocalSize.current
  val snapshot =
      WidgetSnapshot.decode(
          currentState<HomeWidgetGlanceState>()
              .preferences
              .getString(WidgetSnapshot.STORAGE_KEY, null)
      )
  val state = WidgetState.resolve(snapshot, System.currentTimeMillis(), requiresPremium)
  val strings = snapshot?.strings
  val views = WidgetViews(context, size.width.value, size.height.value)

  val remoteViews =
      when (state) {
        is WidgetState.Prayer ->
            views.prayer(
                state.prayer,
                strings?.nextPrayer ?: context.getString(R.string.widget_next_prayer),
            )
        WidgetState.Locked ->
            views.locked(
                strings?.unlockTitle ?: context.getString(R.string.widget_unlock_title),
                strings?.unlockCta ?: context.getString(R.string.widget_unlock_cta),
            )
        WidgetState.Refresh ->
            views.refresh(
                strings?.refreshTitle ?: context.getString(R.string.widget_refresh_title),
                strings?.refreshCta ?: context.getString(R.string.widget_refresh_cta),
            )
      }

  val url =
      when (state) {
        is WidgetState.Prayer,
        WidgetState.Refresh -> "https://nour-community.com/widget/prayer"
        WidgetState.Locked -> "https://nour-community.com/premium?ctx=widget"
      }
  // Explicit ACTION_VIEW intent: `app_links` reads its data, so taps go through
  // DeepLinksServices like every other link.
  val open =
      Intent(Intent.ACTION_VIEW, Uri.parse(url), context, MainActivity::class.java)
          .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

  Box(
      modifier =
          GlanceModifier.fillMaxSize().appWidgetBackground().clickable(actionStartActivity(open))
  ) {
    AndroidRemoteViews(remoteViews, modifier = GlanceModifier.fillMaxSize())
  }
}
