package com.nourcommunity.nour.widgets

import android.graphics.Color

/**
 * Colours of the app's design system (`UIColorsToken`) needed from code. The ones used by the XML
 * layouts and drawables are in `res/values/widget_colors.xml`.
 */
object WidgetTokens {
  /** `bgSurface` */
  val bgSurface: Int = Color.rgb(0x1A, 0x1A, 0x1A)

  /** `bgPrimary` */
  val bgPrimary: Int = Color.rgb(0x10, 0x10, 0x10)

  /** `textYellow` */
  val textYellow: Int = Color.rgb(0xE8, 0xC5, 0x70)

  /** `textParagraph` */
  val textParagraph: Int = Color.argb(153, 255, 255, 255)

  /** `bgPriYellow` */
  val gold: Int = Color.rgb(0xC5, 0x9F, 0x54)
  val goldEnd: Int = Color.rgb(0xDC, 0xB7, 0x70)

  /** `bgPremiumBanner` */
  val bannerStart: Int = Color.rgb(0x2C, 0x27, 0x1C)
  val bannerEnd: Int = Color.rgb(0x22, 0x1E, 0x15)

  /** `pastelGreen` */
  val pastelGreen: Int = Color.rgb(0x00, 0xA2, 0x80)

  /** Completed and missed days of `UIStreakDay`. */
  val dayValidated: Int = Color.rgb(0x13, 0x59, 0x11)
  val dayMissed: Int = Color.rgb(0xFF, 0x54, 0x54)

  val beadOff: Int = Color.argb(89, 0x7A, 0x5D, 0x2A)
  val beadLight: Int = Color.rgb(0xFF, 0xED, 0xC2)

  /** Background of the Premium widgets, sampled on the mockups. */
  val premiumColors: IntArray =
      intArrayOf(
          Color.rgb(0x46, 0x56, 0x42),
          Color.rgb(0x40, 0x4F, 0x3B),
          Color.rgb(0x2E, 0x35, 0x2A),
          Color.rgb(0x1C, 0x1F, 0x1A),
          bgPrimary,
      )
  val premiumStops: FloatArray = floatArrayOf(0f, 0.15f, 0.37f, 0.52f, 0.66f)

  /** The artwork overlay goes from 10 % of [bgSurface] at the top to 100 % at 88 % of the height. */
  const val OVERLAY_TOP_ALPHA = 0.1f
  const val OVERLAY_END = 0.88f

  fun white(alpha: Float): Int = Color.argb((255 * alpha).toInt(), 255, 255, 255)

  fun yellow(alpha: Float): Int = Color.argb((255 * alpha).toInt(), 0xE8, 0xC5, 0x70)
}
