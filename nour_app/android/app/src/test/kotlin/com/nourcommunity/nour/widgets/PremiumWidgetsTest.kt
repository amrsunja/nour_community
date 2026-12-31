package com.nourcommunity.nour.widgets

import java.io.File
import java.time.ZoneId
import java.util.TimeZone
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Rules of the Premium widgets. Cases shared with Dart and iOS (`test/fixtures/home_widgets/`). */
class PremiumWidgetsTest {
  // Unit tests run in android/app.
  private fun fixture(name: String) = File("../../test/fixtures/home_widgets/$name.json").readText()

  private fun JSONArray.objects() = List(length()) { getJSONObject(it) }

  private fun JSONObject.text(key: String) = if (isNull(key)) null else getString(key)

  private fun widget(key: String): Pair<WidgetKind, WidgetSize> {
    val (kind, size) = key.uppercase().split("_")
    return WidgetKind.valueOf(kind) to WidgetSize.valueOf(size)
  }

  @Test
  fun premiumStates() {
    val cases = JSONArray(fixture("premium_cases")).objects()
    assertTrue(cases.isNotEmpty())
    for (case in cases) {
      val snapshot = WidgetSnapshot.decode(case.text("snapshot"))
      val now = case.getLong("now")
      val expected = case.getJSONObject("expected")
      for (key in expected.keys()) {
        val (kind, size) = widget(key)
        val state =
            if (key == "prayer_small") {
              when (WidgetState.resolve(snapshot, now, WidgetAccess.requiresPremium(kind, size))) {
                is WidgetState.Prayer -> "content"
                WidgetState.Locked -> "locked"
                WidgetState.Refresh -> "refresh"
              }
            } else {
              when (WidgetContent.resolve(kind, size, snapshot, TapContent(), now)) {
                WidgetContent.Locked -> "locked"
                WidgetContent.Refresh -> "refresh"
                else -> "content"
              }
            }
        assertEquals("${case.getString("name")}: $key", expected.getString(key), state)
      }
    }
  }

  @Test
  fun onlyTheSmallPrayerWidgetIsFree() {
    for (kind in WidgetKind.entries) {
      for (size in WidgetSize.entries) {
        assertEquals(
            !(kind == WidgetKind.PRAYER && size == WidgetSize.SMALL),
            WidgetAccess.requiresPremium(kind, size))
      }
    }
  }

  @Test
  fun prayerDay() {
    val root = JSONObject(fixture("prayer_day_cases"))
    val snapshot = WidgetSnapshot.decode(root.getString("snapshot"))
    for (case in root.getJSONArray("cases").objects()) {
      val name = case.getString("name")
      val content =
          WidgetContent.resolve(
              WidgetKind.PRAYER, WidgetSize.LARGE, snapshot, TapContent(), case.getLong("now"))
      val day = (content as WidgetContent.Prayers).day
      assertEquals(name, case.getString("next"), day.next.slot.name)
      assertEquals(name, case.getString("dateLabel"), day.day?.dateLabel)
      assertEquals(name, List(5) { case.getString("date") }, day.prayers.map { it.day })
      assertTrue(name, day.next in day.prayers)
    }
  }

  @Test
  fun streak() {
    for (case in JSONArray(fixture("streak_cases")).objects()) {
      val name = case.getString("name")
      val state =
          StreakState.of(
              case.getInt("days"), LocalDay.parse(case.text("lastCounted")),
              LocalDay.parse(case.getString("today"))!!,
              case.optJSONArray("completed")
                  ?.let { days -> List(days.length()) { LocalDay.parse(days.getString(it))!! } }
                  .orEmpty())
      assertEquals(name, case.getInt("streak"), state.days)
      assertEquals(name, case.getString("art"), state.artwork.name.lowercase())
      val week = case.getJSONArray("week")
      assertEquals(name, List(7) { week.getString(it) }, state.week.map { it.name.lowercase() })
    }
  }

  @Test
  fun tasbihCases() {
    for (case in JSONArray(fixture("tasbih_cases")).objects()) {
      val name = case.getString("name")
      val taps =
          TapContent(
              case.getJSONArray("pending").objects().map {
                TapContent.Batch(
                    it.getString("id"), it.getString("session"), it.getInt("dhikrId"),
                    it.getString("day"), it.getInt("count"), closed = true)
              },
              if (case.isNull("stored")) null else case.getInt("stored"),
              case.getString("today"),
          )
      val today = LocalDay.parse(case.getString("today"))!!
      val state = TasbihState.of(WidgetSnapshot.tasbih(case.getJSONObject("tasbih")), taps, today)!!
      val expected = case.getJSONObject("expected")
      assertEquals(name, expected.getInt("selected"), state.selected.item.id)
      expected.getJSONArray("rows").objects().forEachIndexed { index, row ->
        val actual = state.rows[index]
        assertEquals("$name row $index total", row.getInt("total"), actual.total)
        assertEquals("$name row $index round", row.getInt("round"), actual.round)
        assertEquals("$name row $index beads", row.getInt("beads"), actual.litBeads)
        assertEquals("$name row $index completed", row.getBoolean("completed"), actual.completed)
      }
      val visible = expected.getJSONArray("visible")
      assertEquals(name, List(visible.length()) { visible.getInt(it) }, state.visible.map { it.item.id })
      assertEquals(name, expected.getInt("afterTap"), state.selectedAfterTap)
    }
  }

  private fun tasbih(session: String = "s1") =
      WidgetSnapshot.Tasbih(
          "2026-12-26", session,
          (1..4).map { WidgetSnapshot.Tasbih.Item(it, "", "D$it", 33, "", 0) }, emptySet())

  private val today = LocalDay.parse("2026-12-26")!!

  @Test
  fun tapsAfterClosingGoIntoANewBatch() {
    var taps = TapContent().tap(tasbih(), today).tap(tasbih(), today)
    val closed = taps.close("s1").batches
    assertEquals(listOf(2), closed.map { it.count })
    taps = taps.close("s1").tap(tasbih(), today)
    assertEquals(listOf(2, 1), taps.batches.map { it.count })
    // A batch keeps its id until it is deleted: sending it again is safe.
    assertEquals(closed[0].id, taps.close("s1").batches[0].id)
    assertEquals(listOf(1), taps.delete(setOf(closed[0].id)).batches.map { it.count })
  }

  @Test
  fun tapsOfAnotherAccountAreErased() {
    assertEquals(
        emptyList<TapContent.Batch>(), TapContent().tap(tasbih("old"), today).close("new").batches)
  }

  @Test
  fun tapsSurviveStorage() {
    val taps = TapContent().tap(tasbih(), today).close("s1").tap(tasbih(), today)
    assertEquals(taps, TapContent.decode(taps.encode()))
    assertEquals(TapContent(), TapContent.decode(TapContent().encode()))
    assertEquals(TapContent(), TapContent.decode("{broken"))
  }

  @Test
  fun dotsSelectTheNextDhikrAndTheChoiceEndsWithTheDay() {
    val taps = TapContent().selectNext(tasbih(), today)
    assertEquals(2, TasbihState.of(tasbih(), taps, today)!!.selected.item.id)
    val tomorrow = LocalDay.parse("2026-12-27")!!
    assertEquals(1, TasbihState.of(tasbih(), taps, tomorrow)!!.selected.item.id)
  }

  @Test
  fun updateTimes() {
    val cases = JSONArray(fixture("premium_cases")).objects()
    fun snapshot(name: String) =
        WidgetSnapshot.decode(cases.first { it.getString("name") == name }.text("snapshot"))
    // 27 March 2027, 12:00 in Paris: the next night loses an hour.
    val now = 1_806_145_200_000L
    val paris = ZoneId.of("Europe/Paris")
    val premium = snapshot("premium without end date")
    val times = WidgetTimes.of(WidgetKind.STREAK, WidgetSize.SMALL, premium, now, paris)
    assertEquals(30, times.size)
    assertEquals(now + 12 * 3_600_000L, times[0])
    assertEquals(23 * 3_600_000L, times[1] - times[0])
    assertTrue(
        WidgetTimes.of(WidgetKind.AYAH, WidgetSize.LARGE, premium, now).all { it % LocalDay.DAY_MS == 0L })

    val ending = snapshot("premium one minute before its end")!!
    val end = ending.premium!!.accessUntil!!
    assertTrue(end in WidgetTimes.of(WidgetKind.PRAYER, WidgetSize.LARGE, ending, end - 60_000))
    assertFalse(end in WidgetTimes.of(WidgetKind.PRAYER, WidgetSize.SMALL, ending, end - 60_000))
    assertEquals(
        emptyList<Long>(),
        WidgetTimes.of(WidgetKind.STREAK, WidgetSize.SMALL, snapshot("never premium"), now))
  }

  @Test
  fun localDay() {
    val instant = 1_798_326_000_000L // 2026-12-26T23:00:00Z
    assertEquals("2026-12-27", LocalDay.of(instant, TimeZone.getTimeZone("Europe/Paris").toZoneId()).text)
    assertEquals("2026-12-26", LocalDay.of(instant, ZoneId.of("UTC")).text)
    assertEquals(5, today.weekdayIndex)
    assertNull(LocalDay.parse("nothing"))
  }

  @Test
  fun onlyTheRecitationHostIsPlayed() {
    assertTrue(AyahAudioService.isAllowed("https://cdn.islamic.network/quran/audio/128/ar.alafasy/1.mp3"))
    for (bad in
        listOf(
            "", "http://cdn.islamic.network/1.mp3", "https://evil.example/1.mp3",
            "https://cdn.islamic.network.evil.example/1.mp3", "https://x@cdn.islamic.network/1.mp3",
            "file:///1.mp3", "https://a b")) assertFalse(bad, AyahAudioService.isAllowed(bad))
  }

  @Test
  fun verseLayoutSteps() {
    // Heights proportional to the size: 10 lines of Arabic, 5 of translation.
    fun fit(height: Float, translation: Boolean = true) =
        AyahFit.resolve(height, 30f, 20f, { it * 10 }, if (translation) { size -> size * 5 } else null)
    assertEquals(AyahFit(30f, 20f), fit(1000f))
    val smaller = fit(300f)!!
    assertTrue(smaller.arabic < 30f && smaller.translation!! >= AyahFit.MIN_TRANSLATION)
    assertNull(fit(200f)!!.translation)
    assertNull(fit(150f))
    assertNotNull(fit(200f, translation = false))
  }
}
