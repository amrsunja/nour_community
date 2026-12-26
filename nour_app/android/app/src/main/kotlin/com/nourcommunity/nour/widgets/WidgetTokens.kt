package com.nourcommunity.nour.widgets

import android.graphics.Color

/**
 * Colours of the app's design system (`UIColorsToken`) needed from code. The ones used by the XML
 * layouts and drawables are in `res/values/widget_colors.xml`.
 */
object WidgetTokens {
  /** `bgSurface` */
  val bgSurface: Int = Color.rgb(0x1A, 0x1A, 0x1A)

  /** The artwork overlay goes from 10 % of [bgSurface] at the top to 100 % at 88 % of the height. */
  const val OVERLAY_TOP_ALPHA = 0.1f
  const val OVERLAY_END = 0.88f
}
