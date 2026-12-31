package com.nourcommunity.nour.widgets

enum class WidgetKind { PRAYER, AYAH, TASBIH, STREAK }

enum class WidgetSize { SMALL, MEDIUM, LARGE }

/**
 * Premium gate (base guide §4.3): the app reduced the server status to dates, native code only
 * compares them.
 */
enum class WidgetAccess {
  OPEN,
  LOCKED,
  REFRESH;

  companion object {
    /** Everything is Premium except the small prayer widget. The only place that knows it. */
    fun requiresPremium(kind: WidgetKind, size: WidgetSize): Boolean =
        !(kind == WidgetKind.PRAYER && size == WidgetSize.SMALL)

    /** Checked before anything else, so a locked widget shows no personal data. */
    fun resolve(snapshot: WidgetSnapshot?, now: Long): WidgetAccess {
      val premium = snapshot?.premium ?: return REFRESH
      if (!premium.active) return LOCKED
      if (premium.accessUntil != null && premium.accessUntil <= now) {
        return if (premium.lockedOnExpiry) LOCKED else REFRESH
      }
      return OPEN
    }
  }
}

/** Content of a Premium widget, or one of the two state views. */
sealed interface WidgetContent {
  data class Prayers(val day: PrayerDay) : WidgetContent

  data class Verse(val ayah: WidgetSnapshot.Ayah) : WidgetContent

  data class Beads(val state: TasbihState) : WidgetContent

  data class Flames(val state: StreakState, val label: String) : WidgetContent

  data object Locked : WidgetContent

  data object Refresh : WidgetContent

  companion object {
    fun resolve(
        kind: WidgetKind,
        size: WidgetSize,
        snapshot: WidgetSnapshot?,
        taps: TapContent,
        now: Long,
        today: LocalDay = LocalDay.of(now),
    ): WidgetContent {
      if (kind == WidgetKind.PRAYER) {
        val state = WidgetState.resolve(snapshot, now, WidgetAccess.requiresPremium(kind, size))
        return when (state) {
          WidgetState.Locked -> Locked
          WidgetState.Refresh -> Refresh
          is WidgetState.Prayer ->
              PrayerDay.resolve(checkNotNull(snapshot), state.prayer)?.let(::Prayers) ?: Refresh
        }
      }
      when (WidgetAccess.resolve(snapshot, now)) {
        WidgetAccess.LOCKED -> return Locked
        WidgetAccess.REFRESH -> return Refresh
        WidgetAccess.OPEN -> Unit
      }
      val content =
          when (kind) {
            WidgetKind.AYAH -> todaysAyah(snapshot, now)?.let(::Verse)
            WidgetKind.TASBIH -> snapshot?.tasbih?.let { TasbihState.of(it, taps, today) }?.let(::Beads)
            else ->
                snapshot?.streak?.let { streak ->
                  val state =
                      StreakState.of(
                          streak.days, LocalDay.parse(streak.lastCounted), today,
                          streak.completed.mapNotNull(LocalDay::parse))
                  Flames(state, if (state.days == 0) streak.labelZero else streak.label)
                }
          }
      return content ?: Refresh
    }

    /** Verse of the UTC day, like the daily verse of the app. */
    fun todaysAyah(snapshot: WidgetSnapshot?, now: Long): WidgetSnapshot.Ayah? {
      val day = LocalDay.utcDay(now)
      return snapshot?.ayahs?.firstOrNull { it.day == day }
    }
  }
}
