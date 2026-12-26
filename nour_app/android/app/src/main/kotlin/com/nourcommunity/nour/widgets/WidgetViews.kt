package com.nourcommunity.nour.widgets

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Shader
import android.graphics.Typeface
import android.os.Build
import android.os.SystemClock
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.annotation.DrawableRes
import androidx.core.graphics.ColorUtils
import com.nourcommunity.nour.R
import kotlin.math.max
import kotlin.math.min

/**
 * Builds the three views as `RemoteViews`. Glance hosts them: it has neither a countdown, nor a
 * "shrink to fit" text, nor a way to force a left-to-right row (docs §7.2, §8.1, §8.4).
 *
 * Text sizes are fractions of the widget side, measured on the mockups, so every launcher grid
 * keeps the same proportions.
 */
class WidgetViews(private val context: Context, widthDp: Float, heightDp: Float) {
  private val density = context.resources.displayMetrics.density
  private val width = widthDp * density
  private val height = heightDp * density
  private val side = min(width, height)

  /** Follows the font size setting as far as the layout allows. */
  private val unit = side * context.resources.configuration.fontScale.coerceIn(0.9f, 1.15f)

  // ── Next prayer, small (§8.1) ─────────────────────────────────────────────

  fun prayer(prayer: WidgetSnapshot.Prayer, caption: String): RemoteViews =
      RemoteViews(context.packageName, R.layout.widget_prayer_small).apply {
        setImageViewBitmap(R.id.widget_artwork, artwork(prayer.slot))
        val inset = (side * 0.1f).toInt()
        setViewPadding(R.id.widget_content, (side * 0.07f).toInt(), inset, (side * 0.07f).toInt(), inset)

        val room = width - 2 * side * 0.07f
        setText(R.id.widget_caption, caption, unit * 0.077f, room, REGULAR)
        setText(R.id.widget_name, prayer.name, unit * 0.155f, room, MEDIUM)
        setText(R.id.widget_time, prayer.label, unit * 0.085f, room, MEDIUM)
        // The name sits slightly above the centre.
        setViewPadding(R.id.widget_time, 0, (side * 0.015f).toInt(), 0, (side * 0.05f).toInt())
        if (prayer.iqama > 0) {
          setViewVisibility(R.id.widget_iqama, View.VISIBLE)
          setText(R.id.widget_iqama, "+${prayer.iqama}", unit * 0.075f, room, MEDIUM)
          setViewPadding(R.id.widget_iqama, (side * 0.045f).toInt(), 0, 0, 0)
        } else {
          setViewVisibility(R.id.widget_iqama, View.GONE)
        }

        setTextViewTextSize(R.id.widget_countdown, TypedValue.COMPLEX_UNIT_PX, unit * 0.08f)
        // Count-down mode must be set before the base.
        setChronometerCountDown(R.id.widget_countdown, true)
        val base = SystemClock.elapsedRealtime() + (prayer.at - System.currentTimeMillis())
        setChronometer(R.id.widget_countdown, base, null, true)

        // One label for the whole widget: the ticking countdown is never read out.
        setContentDescription(R.id.widget_root, "$caption, ${prayer.name}, ${prayer.label}")
      }

  // ── State views (§8.2, §8.3) ──────────────────────────────────────────────

  /** Premium size without Premium. Never used by the free widget. */
  fun locked(title: String, cta: String): RemoteViews = state(R.layout.widget_locked, title, cta)

  /** Data missing or out of date: calm, no Premium wording. */
  fun refresh(title: String, cta: String): RemoteViews = state(R.layout.widget_refresh, title, cta)

  private fun state(layout: Int, title: String, cta: String): RemoteViews =
      RemoteViews(context.packageName, layout).apply {
        val inset = (side * 0.1f).toInt()
        setViewPadding(R.id.widget_content, inset, inset, inset, inset)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
          setViewLayoutHeight(R.id.widget_icon, side * 0.2f, TypedValue.COMPLEX_UNIT_PX)
        }
        val room = width - 2 * inset
        // Up to three lines; words rarely fill a line completely.
        setText(R.id.widget_title, title, side * 0.09f, room * 2.4f, MEDIUM)
        setText(R.id.widget_cta, cta, side * 0.076f, room - 24 * density, MEDIUM)
        setContentDescription(R.id.widget_root, "$title. $cta")
      }

  /** Sets [text] at [size] px, shrunk (down to 60 %) until it fits in [room] px. */
  private fun RemoteViews.setText(id: Int, text: String, size: Float, room: Float, font: Typeface) {
    val paint = Paint().apply { typeface = font; textSize = size }
    val scale = (room / max(paint.measureText(text), 1f)).coerceIn(0.6f, 1f)
    setTextViewText(id, text)
    setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_PX, size * scale)
  }

  /**
   * Artwork, centre-cropped, under the dark overlay. Drawn into one bitmap because views can only
   * clip their corners from Android 12: before, the corners must be in the picture itself.
   */
  private fun artwork(slot: WidgetSnapshot.Slot): Bitmap {
    // The source is 411 px high: more pixels would only make the update heavier.
    val scale = min(1f, MAX_ARTWORK_PX / max(width, height))
    val w = max(1, (width * scale).toInt())
    val h = max(1, (height * scale).toInt())
    val source = BitmapFactory.decodeResource(context.resources, artworkOf(slot))
    val cover = max(w / source.width.toFloat(), h / source.height.toFloat())
    val shader =
        BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
          setLocalMatrix(
              Matrix().apply {
                setScale(cover, cover)
                postTranslate((w - source.width * cover) / 2, (h - source.height * cover) / 2)
              }
          )
        }
    val overlay =
        LinearGradient(
            0f,
            0f,
            0f,
            h * WidgetTokens.OVERLAY_END,
            ColorUtils.setAlphaComponent(
                WidgetTokens.bgSurface,
                (255 * WidgetTokens.OVERLAY_TOP_ALPHA).toInt(),
            ),
            WidgetTokens.bgSurface,
            Shader.TileMode.CLAMP,
        )
    val radius =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) 0f
        else context.resources.getDimension(R.dimen.widget_corner_radius) * scale

    val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bitmap)
    for (layer in listOf(shader, overlay)) {
      val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply { this.shader = layer }
      canvas.drawRoundRect(0f, 0f, w.toFloat(), h.toFloat(), radius, radius, paint)
    }
    return bitmap
  }

  @DrawableRes
  private fun artworkOf(slot: WidgetSnapshot.Slot): Int =
      when (slot) {
        WidgetSnapshot.Slot.fajr -> R.drawable.widget_prayer_fajr
        WidgetSnapshot.Slot.dhuhr -> R.drawable.widget_prayer_dhuhr
        WidgetSnapshot.Slot.asr -> R.drawable.widget_prayer_asr
        WidgetSnapshot.Slot.maghrib -> R.drawable.widget_prayer_maghrib
        WidgetSnapshot.Slot.isha -> R.drawable.widget_prayer_isha
      }

  private companion object {
    const val MAX_ARTWORK_PX = 600f
    val REGULAR: Typeface = Typeface.create("sans-serif", Typeface.NORMAL)
    val MEDIUM: Typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
  }
}
