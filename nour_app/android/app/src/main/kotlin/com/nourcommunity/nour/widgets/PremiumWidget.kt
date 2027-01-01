package com.nourcommunity.nour.widgets

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.SystemClock
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.Action
import androidx.glance.action.ActionParameters
import androidx.glance.action.clickable
import androidx.glance.appwidget.AndroidRemoteViews
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.action.actionStartService
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.updateAll
import androidx.glance.currentState
import androidx.glance.layout.Box
import androidx.glance.layout.Spacer
import androidx.glance.layout.absolutePadding
import androidx.glance.layout.fillMaxSize
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import com.nourcommunity.nour.MainActivity
import com.nourcommunity.nour.R
import es.antonborri.home_widget.HomeWidgetGlanceState
import es.antonborri.home_widget.HomeWidgetGlanceStateDefinition
import es.antonborri.home_widget.HomeWidgetGlanceWidgetReceiver

/** The nine Premium widgets: one kind and one size each, sharing the same drawing code. */
abstract class PremiumWidget(val kind: WidgetKind, val size: WidgetSize) : GlanceAppWidget() {
  override val stateDefinition = HomeWidgetGlanceStateDefinition()
  override val sizeMode = SizeMode.Exact

  override suspend fun provideGlance(context: Context, id: GlanceId) {
    provideContent { PremiumWidgetContent(kind, size) }
  }
}

class PrayerMediumWidget : PremiumWidget(WidgetKind.PRAYER, WidgetSize.MEDIUM)

class PrayerLargeWidget : PremiumWidget(WidgetKind.PRAYER, WidgetSize.LARGE)

class AyahMediumWidget : PremiumWidget(WidgetKind.AYAH, WidgetSize.MEDIUM)

class AyahLargeWidget : PremiumWidget(WidgetKind.AYAH, WidgetSize.LARGE)

class TasbihSmallWidget : PremiumWidget(WidgetKind.TASBIH, WidgetSize.SMALL)

class TasbihMediumWidget : PremiumWidget(WidgetKind.TASBIH, WidgetSize.MEDIUM)

class TasbihLargeWidget : PremiumWidget(WidgetKind.TASBIH, WidgetSize.LARGE)

class StreakSmallWidget : PremiumWidget(WidgetKind.STREAK, WidgetSize.SMALL)

class StreakMediumWidget : PremiumWidget(WidgetKind.STREAK, WidgetSize.MEDIUM)

// Names used by `HomeWidgetKind` in Dart and by the manifest.

class PrayerMediumWidgetReceiver : HomeWidgetGlanceWidgetReceiver<PrayerMediumWidget>() {
  override val glanceAppWidget = PrayerMediumWidget()
}

class PrayerLargeWidgetReceiver : HomeWidgetGlanceWidgetReceiver<PrayerLargeWidget>() {
  override val glanceAppWidget = PrayerLargeWidget()
}

class AyahMediumWidgetReceiver : HomeWidgetGlanceWidgetReceiver<AyahMediumWidget>() {
  override val glanceAppWidget = AyahMediumWidget()
}

class AyahLargeWidgetReceiver : HomeWidgetGlanceWidgetReceiver<AyahLargeWidget>() {
  override val glanceAppWidget = AyahLargeWidget()
}

class TasbihSmallWidgetReceiver : HomeWidgetGlanceWidgetReceiver<TasbihSmallWidget>() {
  override val glanceAppWidget = TasbihSmallWidget()
}

class TasbihMediumWidgetReceiver : HomeWidgetGlanceWidgetReceiver<TasbihMediumWidget>() {
  override val glanceAppWidget = TasbihMediumWidget()
}

class TasbihLargeWidgetReceiver : HomeWidgetGlanceWidgetReceiver<TasbihLargeWidget>() {
  override val glanceAppWidget = TasbihLargeWidget()
}

class StreakSmallWidgetReceiver : HomeWidgetGlanceWidgetReceiver<StreakSmallWidget>() {
  override val glanceAppWidget = StreakSmallWidget()
}

class StreakMediumWidgetReceiver : HomeWidgetGlanceWidgetReceiver<StreakMediumWidget>() {
  override val glanceAppWidget = StreakMediumWidget()
}

/** Resolves the state now, draws it, and puts the live views and buttons above the picture. */
@Composable
private fun PremiumWidgetContent(kind: WidgetKind, size: WidgetSize) {
  val context = LocalContext.current
  val space = LocalSize.current
  val snapshot =
      WidgetSnapshot.decode(
          currentState<HomeWidgetGlanceState>()
              .preferences
              .getString(WidgetSnapshot.STORAGE_KEY, null)
      )
  val now = System.currentTimeMillis()
  val content = WidgetContent.resolve(kind, size, snapshot, TapStore.read(context), now)
  val picture =
      PremiumPainter(context, size, space.width.value, space.height.value, WidgetTexts(context, snapshot))
          .draw(kind, content, AyahControls(AyahTextChoice.read(context), AyahAudioService.state(now)))

  Box(
      modifier =
          GlanceModifier.fillMaxSize()
              .appWidgetBackground()
              .clickable(actionStartActivity(openIntent(context, WidgetLinks.of(kind, content))))
  ) {
    AndroidRemoteViews(remoteViews(context, picture), modifier = GlanceModifier.fillMaxSize())
    for (button in picture.buttons) {
      Box(
          modifier =
              GlanceModifier.fillMaxSize()
                  .absolutePadding(
                      left = button.area.left.dp,
                      top = button.area.top.dp,
                      right = button.area.right.dp,
                      bottom = button.area.bottom.dp,
                  )
      ) {
        Spacer(
            modifier =
                GlanceModifier.fillMaxSize()
                    .semantics { contentDescription = button.description }
                    .clickable(action(context, button.action))
        )
      }
    }
  }
}

private fun action(context: Context, button: WidgetButton): Action =
    when (button) {
      WidgetButton.ADD -> actionRunCallback<AddDhikrAction>()
      WidgetButton.NEXT_DHIKR -> actionRunCallback<NextDhikrAction>()
      WidgetButton.TOGGLE_TEXT -> actionRunCallback<ToggleAyahTextAction>()
      // A tap on a widget may start a foreground service from the background.
      WidgetButton.PLAY ->
          actionStartService(Intent(context, AyahAudioService::class.java), isForegroundService = true)
    }

private fun remoteViews(context: Context, picture: WidgetPicture): RemoteViews =
    RemoteViews(context.packageName, R.layout.widget_premium).apply {
      setImageViewBitmap(R.id.widget_picture, picture.bitmap)
      setContentDescription(R.id.widget_root, picture.description)
      val countdown = picture.countdown ?: return@apply
      fun px(dp: Float) = TypedValue.applyDimension(
          TypedValue.COMPLEX_UNIT_DIP, dp, context.resources.displayMetrics).toInt()
      val area = countdown.area
      setViewPadding(R.id.widget_countdown_area, px(area.left), px(area.top), px(area.right), px(area.bottom))
      setViewVisibility(R.id.widget_countdown_area, View.VISIBLE)
      setTextViewTextSize(R.id.widget_countdown, TypedValue.COMPLEX_UNIT_DIP, countdown.textSizeDp)
      // Count-down mode must be set before the base.
      setChronometerCountDown(R.id.widget_countdown, true)
      val base = SystemClock.elapsedRealtime() + (countdown.until - System.currentTimeMillis())
      setChronometer(R.id.widget_countdown, base, null, true)
    }

object WidgetLinks {
  private const val HOST = "https://nour-community.com"
  const val PRAYER = "$HOST/widget/prayer"
  const val AYAH = "$HOST/daily-ayah"
  const val STREAK = "$HOST/widget/streak"
  const val PREMIUM = "$HOST/premium?ctx=widget"

  fun of(kind: WidgetKind, content: WidgetContent): String =
      when (content) {
        WidgetContent.Locked -> PREMIUM
        is WidgetContent.Beads -> "$HOST/dhikr/${content.state.selected.item.id}"
        else ->
            when (kind) {
              WidgetKind.PRAYER -> PRAYER
              WidgetKind.AYAH -> AYAH
              // "Open Nour" without a known dhikr: the app itself.
              WidgetKind.TASBIH,
              WidgetKind.STREAK -> STREAK
            }
      }
}

/**
 * Explicit ACTION_VIEW intent: `app_links` reads its data, so taps go through DeepLinksServices
 * like every other link.
 */
fun openIntent(context: Context, url: String): Intent =
    Intent(Intent.ACTION_VIEW, Uri.parse(url), context, MainActivity::class.java)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

// ── Buttons ─────────────────────────────────────────────────────────────────

/** +1 on the selected dhikr. */
class AddDhikrAction : ActionCallback {
  override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) =
      changeTaps(context) { taps, tasbih, today -> taps.tap(tasbih, today) }
}

class NextDhikrAction : ActionCallback {
  override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) =
      changeTaps(context) { taps, tasbih, today -> taps.selectNext(tasbih, today) }
}

private suspend fun changeTaps(
    context: Context,
    change: (TapContent, WidgetSnapshot.Tasbih, LocalDay) -> TapContent,
) {
  val now = System.currentTimeMillis()
  // The widget can still show its old content for a moment after Premium ended.
  val tasbih = openSnapshot(context, now)?.tasbih
  if (tasbih != null) TapStore.update(context) { change(it, tasbih, LocalDay.of(now)) }
  // The three sizes show the same count.
  TasbihSmallWidget().updateAll(context)
  TasbihMediumWidget().updateAll(context)
  TasbihLargeWidget().updateAll(context)
}

/** `Aa`: translation ↔ transliteration, remembered on the device. */
class ToggleAyahTextAction : ActionCallback {
  override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
    AyahTextChoice.write(context, !AyahTextChoice.read(context))
    AyahLargeWidget().updateAll(context)
  }
}

object AyahTextChoice {
  private const val KEY = "transliteration"

  private fun prefs(context: Context) =
      context.getSharedPreferences("nour_widgets_ayah", Context.MODE_PRIVATE)

  fun read(context: Context): Boolean = prefs(context).getBoolean(KEY, false)

  fun write(context: Context, value: Boolean) {
    prefs(context).edit().putBoolean(KEY, value).commit()
  }

  fun clear(context: Context) {
    prefs(context).edit().clear().commit()
  }
}

/** Snapshot of a user with Premium now, else null. */
fun openSnapshot(context: Context, now: Long): WidgetSnapshot? =
    storedSnapshot(context)?.takeIf { WidgetAccess.resolve(it, now) == WidgetAccess.OPEN }

fun storedSnapshot(context: Context): WidgetSnapshot? =
    WidgetSnapshot.decode(
        es.antonborri.home_widget.HomeWidgetPlugin.getData(context)
            .getString(WidgetSnapshot.STORAGE_KEY, null)
    )

/** Every widget of the app, with its receiver. */
val widgetReceivers: Map<Class<out HomeWidgetGlanceWidgetReceiver<*>>, Pair<WidgetKind, WidgetSize>> =
    mapOf(
        PrayerSmallWidgetReceiver::class.java to (WidgetKind.PRAYER to WidgetSize.SMALL),
        PrayerMediumWidgetReceiver::class.java to (WidgetKind.PRAYER to WidgetSize.MEDIUM),
        PrayerLargeWidgetReceiver::class.java to (WidgetKind.PRAYER to WidgetSize.LARGE),
        AyahMediumWidgetReceiver::class.java to (WidgetKind.AYAH to WidgetSize.MEDIUM),
        AyahLargeWidgetReceiver::class.java to (WidgetKind.AYAH to WidgetSize.LARGE),
        TasbihSmallWidgetReceiver::class.java to (WidgetKind.TASBIH to WidgetSize.SMALL),
        TasbihMediumWidgetReceiver::class.java to (WidgetKind.TASBIH to WidgetSize.MEDIUM),
        TasbihLargeWidgetReceiver::class.java to (WidgetKind.TASBIH to WidgetSize.LARGE),
        StreakSmallWidgetReceiver::class.java to (WidgetKind.STREAK to WidgetSize.SMALL),
        StreakMediumWidgetReceiver::class.java to (WidgetKind.STREAK to WidgetSize.MEDIUM),
    )

/** Asks the system to redraw the placed widgets of [receiver]. */
fun redraw(context: Context, receiver: Class<*>) {
  val ids = AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, receiver))
  if (ids.isNotEmpty()) context.sendBroadcast(updateIntent(context, receiver, ids))
}

fun updateIntent(context: Context, receiver: Class<*>, ids: IntArray): Intent =
    Intent(context, receiver)
        .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
        .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
