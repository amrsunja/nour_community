package com.nourcommunity.nour.widgets

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.os.Build
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.TextUtils
import androidx.annotation.DrawableRes
import com.nourcommunity.nour.R
import kotlin.math.max
import kotlin.math.min

enum class Side { START, CENTER, END }

/**
 * Drawing surface of a Premium widget, in the pixels of its mockup. The widget is drawn as one
 * picture: `RemoteViews` can neither use the Quran font, nor measure a wrapped text, nor place
 * beads on a circle, and one renderer keeps every size of every launcher identical. Spoken texts
 * and buttons are real views above the picture (`PremiumWidget.kt`).
 *
 * [w] and [h] are at least the mockup's size, more when the launcher's cells have another shape.
 * Horizontal positions are counted from the reading start, so right-to-left layouts mirror.
 */
class MockupCanvas(
    private val context: Context,
    val widthDp: Float,
    val heightDp: Float,
    mockupWidth: Float,
    mockupHeight: Float,
    val rtl: Boolean,
) {
  /** dp per mockup pixel. */
  val unit = min(widthDp / mockupWidth, heightDp / mockupHeight)
  val w = widthDp / unit
  val h = heightDp / unit

  private val density = context.resources.displayMetrics.density

  /** At display size, except on huge widgets: Android limits the memory of a widget's pictures. */
  private val pixels = min(density, MAX_PICTURE_PX / max(widthDp, heightDp))
  private val textScale = context.resources.configuration.fontScale.coerceIn(0.9f, 1.15f)

  val bitmap: Bitmap =
      Bitmap.createBitmap(
          max(1, (widthDp * pixels).toInt()),
          max(1, (heightDp * pixels).toInt()),
          Bitmap.Config.ARGB_8888,
      )
  val canvas = Canvas(bitmap).apply { scale(pixels * unit, pixels * unit) }

  // ── Background ────────────────────────────────────────────────────────────

  /** Before Android 12 views can't clip their corners: they are in the picture itself. */
  fun background(shader: Shader) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
      val radius =
          context.resources.getDimension(R.dimen.widget_corner_radius) / density / unit
      canvas.clipPath(
          Path().apply { addRoundRect(RectF(0f, 0f, w, h), radius, radius, Path.Direction.CW) }
      )
    }
    canvas.drawRect(0f, 0f, w, h, fill().apply { this.shader = shader })
  }

  fun premiumBackground() {
    background(
        LinearGradient(
            0f, 0f, 0f, h, WidgetTokens.premiumColors, WidgetTokens.premiumStops, Shader.TileMode.CLAMP)
    )
    val pattern = decode(R.drawable.widget_premium_pattern)
    val scale = w / pattern.width
    val height = pattern.height * scale
    // Fades out with the green.
    val layer = canvas.saveLayer(0f, 0f, w, min(h, height), null)
    canvas.drawBitmap(
        pattern, null, RectF(0f, 0f, w, height), Paint(Paint.FILTER_BITMAP_FLAG).apply { alpha = 128 })
    canvas.drawRect(
        0f, 0f, w, height,
        Paint().apply {
          shader =
              LinearGradient(0f, 0f, 0f, h * 0.9f, Color.BLACK, Color.TRANSPARENT, Shader.TileMode.CLAMP)
          xfermode = android.graphics.PorterDuffXfermode(android.graphics.PorterDuff.Mode.DST_IN)
        },
    )
    canvas.restoreToCount(layer)
  }

  fun vertical(top: Int, bottom: Int): Shader =
      LinearGradient(0f, 0f, 0f, h, top, bottom, Shader.TileMode.CLAMP)

  // ── Positions ─────────────────────────────────────────────────────────────

  /** Rectangle whose [start] is counted from the reading start. */
  fun rect(start: Float, top: Float, width: Float, height: Float): RectF {
    val left = if (rtl) w - start - width else start
    return RectF(left, top, left + width, top + height)
  }

  // ── Text ──────────────────────────────────────────────────────────────────

  fun paint(size: Float, color: Int, face: Typeface = REGULAR): TextPaint =
      TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG).apply {
        textSize = size * textScale
        this.color = color
        typeface = face
      }

  /**
   * One line, vertically centred on [cy], shrunk down to 60 % when longer than [room]. [x] is the
   * distance from the start edge, from the end edge, or the centre. Returns the width used.
   */
  fun text(
      text: String,
      x: Float,
      cy: Float,
      paint: TextPaint,
      room: Float,
      side: Side = Side.START,
  ): Float {
    if (text.isEmpty()) return 0f
    paint.textSize *= (room / max(paint.measureText(text), 1f)).coerceIn(0.6f, 1f)
    val shown = TextUtils.ellipsize(text, paint, room + 1f, TextUtils.TruncateAt.END).toString()
    val width = paint.measureText(shown)
    val left =
        when (side) {
          Side.CENTER -> (if (rtl) w - x else x) - width / 2
          Side.START -> if (rtl) w - x - width else x
          Side.END -> if (rtl) x else w - x - width
        }
    val metrics = paint.fontMetrics
    canvas.drawText(shown, left, cy - (metrics.ascent + metrics.descent) / 2, paint)
    return width
  }

  /** `05:03 +10`, a block always read left to right. [x] is counted like in [text]. */
  fun time(
      prayer: WidgetSnapshot.Prayer,
      x: Float,
      cy: Float,
      size: Float,
      iqamaSize: Float,
      color: Int,
      side: Side,
      /** Keeps the times of a list aligned when only some have an iqama. */
      iqamaRoom: Float? = null,
  ): Float {
    val time = paint(size, color, MEDIUM)
    val iqama = paint(iqamaSize, color, MEDIUM).apply { alpha = 128 }
    val delay = if (prayer.iqama > 0) "+${prayer.iqama}" else ""
    val gap = if (delay.isEmpty() && iqamaRoom == null) 0f else 7f
    val timeWidth = time.measureText(prayer.label)
    val delayWidth = iqamaRoom ?: iqama.measureText(delay)
    val width = timeWidth + gap + delayWidth
    val left =
        when (side) {
          Side.CENTER -> (w - width) / 2
          Side.START -> if (rtl) w - x - width else x
          Side.END -> if (rtl) x else w - x - width
        }
    val baseline = cy - (time.fontMetrics.ascent + time.fontMetrics.descent) / 2
    canvas.drawText(prayer.label, left, baseline, time)
    canvas.drawText(delay, left + width - iqama.measureText(delay), baseline, iqama)
    return width
  }

  /** Wrapped and centred text. */
  fun layout(text: String, width: Float, paint: TextPaint): StaticLayout =
      StaticLayout.Builder.obtain(text, 0, text.length, paint, width.toInt())
          .setAlignment(Layout.Alignment.ALIGN_CENTER)
          .setTextDirection(TextDirectionHeuristics.FIRSTSTRONG_LTR)
          .setIncludePad(true)
          .build()

  fun draw(layout: StaticLayout, top: Float) {
    canvas.save()
    canvas.translate((w - layout.width) / 2, top)
    layout.draw(canvas)
    canvas.restore()
  }

  /** Paint of the Quran font, [size] in mockup pixels, without the text size setting. */
  fun arabicPaint(size: Float): TextPaint =
      paint(1f, Color.WHITE, arabicFace(context)).apply { textSize = size }

  /**
   * Wrapped Quran text. The font keeps a lot of room for its marks (2.45 times the size), more than
   * the mockups: the lines are brought closer.
   */
  fun arabicLayout(text: String, width: Float, size: Float): StaticLayout {
    val paint = arabicPaint(size)
    val metrics = paint.fontMetrics
    return StaticLayout.Builder.obtain(text, 0, text.length, paint, width.toInt())
        .setAlignment(Layout.Alignment.ALIGN_CENTER)
        .setTextDirection(TextDirectionHeuristics.RTL)
        .setIncludePad(false)
        .setLineSpacing(size * arabicPitch(text) - (metrics.descent - metrics.ascent), 1f)
        .build()
  }

  // ── Shapes ────────────────────────────────────────────────────────────────

  fun fill(color: Int = Color.WHITE): Paint =
      Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply { this.color = color }

  fun stroke(color: Int, width: Float): Paint =
      fill(color).apply {
        style = Paint.Style.STROKE
        strokeWidth = width
      }

  fun round(rect: RectF, radius: Float, paint: Paint) = canvas.drawRoundRect(rect, radius, radius, paint)

  fun gold(rect: RectF): Paint =
      fill().apply {
        shader =
            LinearGradient(
                rect.left, 0f, rect.right, 0f, WidgetTokens.gold, WidgetTokens.goldEnd,
                Shader.TileMode.CLAMP)
      }

  /** A bead of the tasbih: gold with a light centre, or almost dark. */
  fun bead(x: Float, y: Float, side: Float, lit: Boolean) {
    // Opaque when lit: a paint's alpha also applies to its shader.
    val paint = fill(if (lit) WidgetTokens.textYellow else WidgetTokens.beadOff)
    if (lit) {
      paint.shader =
          RadialGradient(
              x, y, side / 2,
              intArrayOf(WidgetTokens.beadLight, WidgetTokens.textYellow, WidgetTokens.gold), null,
              Shader.TileMode.CLAMP)
      paint.setShadowLayer(side * 0.3f, 0f, 0f, WidgetTokens.yellow(0.45f))
    }
    canvas.drawCircle(x, y, side / 2, paint)
  }

  fun image(@DrawableRes id: Int, rect: RectF) =
      canvas.drawBitmap(decode(id), null, rect, Paint(Paint.FILTER_BITMAP_FLAG))

  /** [bitmap] cropped to fill [rect], with round corners. */
  fun cropped(bitmap: Bitmap, rect: RectF, radius: Float) {
    val scale = max(rect.width() / bitmap.width, rect.height() / bitmap.height)
    val shader =
        BitmapShader(bitmap, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
          setLocalMatrix(
              Matrix().apply {
                setScale(scale, scale)
                postTranslate(
                    rect.centerX() - bitmap.width * scale / 2, rect.centerY() - bitmap.height * scale / 2)
              }
          )
        }
    round(rect, radius, fill().apply { this.shader = shader })
  }

  fun decode(@DrawableRes id: Int): Bitmap = BitmapFactory.decodeResource(context.resources, id)

  companion object {
    const val MAX_PICTURE_PX = 1200f

    /**
     * Line height of the Quran text, in font sizes. Pause marks (U+06D6–U+06DC) sit above the
     * letters and need more room, or they would touch the line above. Same as `ArabicText` on iOS.
     */
    fun arabicPitch(text: String): Float = if (text.any { it in '\u06D6'..'\u06DC' }) 2.2f else 1.8f
    val REGULAR: Typeface = Typeface.create("sans-serif", Typeface.NORMAL)
    val MEDIUM: Typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
    val BOLD: Typeface = Typeface.create("sans-serif", Typeface.BOLD)

    private var arabic: Typeface? = null

    /** The font of the Quran in the app, read from Flutter's assets: not shipped twice. */
    fun arabicFace(context: Context): Typeface =
        arabic
            ?: Typeface.createFromAsset(
                    context.assets, "flutter_assets/assets/fonts/AmiriQuran-Regular.ttf")
                .also { arabic = it }
  }
}
