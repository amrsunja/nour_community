package com.nourcommunity.nour.widgets

import kotlin.math.max

/**
 * One text layout of the verse, from the most complete to the smallest (§5.5). The first one whose
 * *measured* height fits is drawn; the text is never cut, and a translation never appears without
 * the Arabic. Same steps as `AyahFit` on iOS.
 */
data class AyahFit(
    /** dp */
    val arabic: Float,
    /** dp, null = Arabic alone. */
    val translation: Float?,
) {
  companion object {
    const val MIN_ARABIC = 16f
    const val MIN_TRANSLATION = 11f

    /** Space between the two texts. */
    fun gap(arabic: Float): Float = arabic * 0.2f

    /**
     * Null: even the Arabic alone is too long → reference and "Read". The two lambdas return the
     * height of the wrapped text for a font size.
     */
    fun resolve(
        height: Float,
        maxArabic: Float,
        maxTranslation: Float,
        arabicHeight: (Float) -> Float,
        translationHeight: ((Float) -> Float)?,
    ): AyahFit? {
      val steps = (10 downTo 0).map { it / 10f }
      fun between(low: Float, high: Float, step: Float) = low + (max(low, high) - low) * step
      if (translationHeight != null) {
        for (step in steps) {
          val a = between(MIN_ARABIC, maxArabic, step)
          val t = between(MIN_TRANSLATION, maxTranslation, step)
          if (arabicHeight(a) + gap(a) + translationHeight(t) <= height) return AyahFit(a, t)
        }
      }
      return steps
          .map { between(MIN_ARABIC, maxArabic, it) }
          .firstOrNull { arabicHeight(it) <= height }
          ?.let { AyahFit(it, null) }
    }
  }
}
