package com.nourcommunity.nour.widgets

import java.util.TimeZone

/** What a widget shows at a given instant. */
sealed interface WidgetState {
  data class Prayer(val prayer: WidgetSnapshot.Prayer) : WidgetState

  data object Locked : WidgetState

  data object Refresh : WidgetState

  companion object {
    /**
     * State resolution (§4.4). `ios/NourWidgets/Core/WidgetState.swift` implements the same rules;
     * both are tested with `test/fixtures/home_widgets/state_cases.json`.
     */
    fun resolve(
        snapshot: WidgetSnapshot?,
        now: Long,
        requiresPremium: Boolean,
        timeZone: TimeZone = TimeZone.getDefault(),
    ): WidgetState {
      if (snapshot == null) return Refresh

      if (requiresPremium) {
        val premium = snapshot.premium ?: return Refresh
        if (!premium.active) return Locked
        if (premium.accessUntil != null && premium.accessUntil <= now) {
          return if (premium.lockedOnExpiry) Locked else Refresh
        }
      }

      val next = snapshot.prayers.firstOrNull { it.at > now } ?: return Refresh

      // The device moved to another timezone: the computed location is outdated.
      if (next.computed && timeZone.getOffset(next.at) != next.utcOffsetMin * 60_000) return Refresh
      return Prayer(next)
    }
  }
}
