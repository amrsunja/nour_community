package com.nourcommunity.nour.widgets

/**
 * Streak on a given local date (§7.1). Same rules as `streak_week.dart` and `StreakState.swift`,
 * tested with the same cases (`streak_cases.json`).
 */
data class StreakState(
    val days: Int,
    /** Monday → Sunday. */
    val week: List<DayState>,
) {
  enum class DayState { VALIDATED, INTERRUPTED, MISSED, ACTUAL, UPCOMING }

  enum class Artwork { EMBERS, FLAME, FLAMES }

  val artwork: Artwork
    get() =
        when {
          days == 0 -> Artwork.EMBERS
          days < LONG_STREAK -> Artwork.FLAME
          else -> Artwork.FLAMES
        }

  companion object {
    /** First value drawn with a group of flames. Same constant on iOS. */
    const val LONG_STREAK = 30

    /** [completed]: completed days, also those outside the run. */
    fun of(
        days: Int,
        lastCounted: LocalDay?,
        today: LocalDay,
        completed: List<LocalDay> = emptyList(),
    ): StreakState {
      // One day ahead after travelling west: treated as today.
      val last = lastCounted?.let { minOf(it.number, today.number) }
      val active = last != null && days > 0 && today.number - last <= 1
      val numbers = completed.map { it.number }.toSet()
      fun isCompleted(day: Long) =
          day in numbers || (last != null && days > 0 && day <= last && last - day < days)
      val todayIndex = today.weekdayIndex
      return StreakState(
          days = if (active) days else 0,
          week =
              List(7) { index ->
                val day = today.number - todayIndex + index
                when {
                  index > todayIndex -> DayState.UPCOMING
                  // Today doesn't count as skipped before it is over.
                  isCompleted(day) ->
                      if (day + 1 < today.number && !isCompleted(day + 1)) DayState.INTERRUPTED
                      else DayState.VALIDATED
                  index == todayIndex -> DayState.ACTUAL
                  else -> DayState.MISSED
                }
              },
      )
    }
  }
}
