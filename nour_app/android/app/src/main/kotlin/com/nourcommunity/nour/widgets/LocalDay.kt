package com.nourcommunity.nour.widgets

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeParseException

/**
 * A calendar date without time: streaks and tasbih counts belong to a date, so instants and
 * daylight-saving changes never matter.
 */
@JvmInline
value class LocalDay(private val date: LocalDate) {
  val number: Long
    get() = date.toEpochDay()

  /** 0 = Monday. */
  val weekdayIndex: Int
    get() = date.dayOfWeek.value - 1

  /** `YYYY-MM-DD` */
  val text: String
    get() = date.toString()

  companion object {
    fun of(epochMillis: Long, zone: ZoneId = ZoneId.systemDefault()): LocalDay =
        LocalDay(Instant.ofEpochMilli(epochMillis).atZone(zone).toLocalDate())

    fun parse(text: String?): LocalDay? =
        try {
          text?.let { LocalDay(LocalDate.parse(it)) }
        } catch (e: DateTimeParseException) {
          null
        }

    /** Whole UTC days since 1970-01-01, like the daily verse of the app. */
    fun utcDay(epochMillis: Long): Long = Math.floorDiv(epochMillis, DAY_MS)

    const val DAY_MS = 86_400_000L
  }
}
