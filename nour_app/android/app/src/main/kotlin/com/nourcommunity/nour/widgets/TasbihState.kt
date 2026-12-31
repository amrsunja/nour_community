package com.nourcommunity.nour.widgets

import kotlin.math.max
import kotlin.math.min

/**
 * What the tasbih widget shows (§6). Same rules as `TasbihState.swift`, tested with the same cases
 * (`tasbih_cases.json`).
 */
data class TasbihState(val rows: List<Row>, val selectedIndex: Int) {
  data class Row(
      val item: WidgetSnapshot.Tasbih.Item,
      /** Taps of the day: server count + pending ones. */
      val total: Int,
  ) {
    val completed: Boolean
      get() = total >= item.target

    /** Count inside the current round. Only for display, never saved. */
    val round: Int
      get() = if (total == 0) 0 else (total - 1) % item.target + 1

    /** Beads drawn: one per count up to 33, in proportion above. */
    val beadCount: Int
      get() = min(item.target, MAX_BEADS)

    /** Lit beads. The last one lights only when the round is full. */
    val litBeads: Int
      get() =
          when {
            item.target <= MAX_BEADS -> round
            round == 0 -> 0
            else -> max(1, round * MAX_BEADS / item.target)
          }

    /** Progress of the first round, full once completed. */
    val progress: Float
      get() = if (completed) 1f else total / item.target.toFloat()
  }

  val selected: Row
    get() = rows[selectedIndex]

  /** Three rows, always including the selected one. */
  val visible: List<Row>
    get() {
      val count = min(VISIBLE_ROWS, rows.size)
      val start = (selectedIndex - 1).coerceIn(0, rows.size - count)
      return rows.subList(start, start + count)
    }

  /**
   * Dhikr selected after one more tap: the same one, or the next incomplete one when the tap ends
   * a round. When all are complete it stays.
   */
  val selectedAfterTap: Int
    get() {
      if ((selected.total + 1) % selected.item.target != 0) return selected.item.id
      for (step in 1 until rows.size) {
        val row = rows[(selectedIndex + step) % rows.size]
        if (!row.completed) return row.item.id
      }
      return selected.item.id
    }

  /** The dots button. */
  val nextDhikr: Int
    get() = rows[(selectedIndex + 1) % rows.size].item.id

  companion object {
    const val MAX_BEADS = 33
    const val VISIBLE_ROWS = 3

    /** Null without any dhikr. */
    fun of(tasbih: WidgetSnapshot.Tasbih, taps: TapContent, today: LocalDay): TasbihState? {
      if (tasbih.items.isEmpty()) return null
      val date = today.text
      // Counts of another day are over: only the taps of today are left.
      val known = tasbih.date == date
      val pending =
          taps.batches.filter {
            it.session == tasbih.session && it.day == date && it.id !in tasbih.appliedBatches
          }
      val rows =
          tasbih.items.map { item ->
            val extra = pending.filter { it.dhikrId == item.id }.sumOf { it.count }
            Row(item, (if (known) item.count else 0) + extra)
          }
      val stored = if (taps.selectedDay == date) taps.selected else null
      val selected =
          rows.indexOfFirst { it.item.id == stored }.takeIf { it >= 0 }
              ?: rows.indexOfFirst { !it.completed }.takeIf { it >= 0 }
              ?: 0
      return TasbihState(rows, selected)
    }
  }
}
