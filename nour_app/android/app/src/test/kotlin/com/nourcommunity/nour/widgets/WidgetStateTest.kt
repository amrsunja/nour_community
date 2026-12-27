package com.nourcommunity.nour.widgets

import java.io.File
import java.util.TimeZone
import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** State cases shared with iOS (`RunnerTests/HomeWidgetsTests.swift`). */
class WidgetStateTest {
  @Test
  fun stateResolution() {
    // Unit tests run in android/app.
    val cases = JSONArray(File("../../test/fixtures/home_widgets/state_cases.json").readText())
    assertTrue(cases.length() > 0)
    for (i in 0 until cases.length()) {
      val case = cases.getJSONObject(i)
      val name = case.getString("name")
      val state =
          WidgetState.resolve(
              WidgetSnapshot.decode(if (case.isNull("snapshot")) null else case.getString("snapshot")),
              now = case.getLong("now"),
              requiresPremium = case.getBoolean("requiresPremium"),
              timeZone = TimeZone.getTimeZone(case.getString("timezone")),
          )
      when (state) {
        is WidgetState.Prayer -> {
          assertEquals(name, "prayer", case.getString("expected"))
          assertEquals(name, case.getString("slot"), state.prayer.slot.name)
        }
        WidgetState.Locked -> assertEquals(name, "locked", case.getString("expected"))
        WidgetState.Refresh -> assertEquals(name, "refresh", case.getString("expected"))
      }
    }
  }
}
