package com.nourcommunity.nour.widgets

import android.content.Context
import android.graphics.Bitmap
import androidx.test.core.app.ApplicationProvider
import java.io.File
import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Draws every Premium widget with the mockup's data. The pictures are written to
 * `build/widget_pictures/` to be compared with the mockup.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], application = android.app.Application::class, qualifiers = "xxhdpi")
class PremiumPainterTest {
  private val context: Context = ApplicationProvider.getApplicationContext()
  private val folder = File("../../build/widget_pictures").apply { mkdirs() }

  private val sizes =
      mapOf(
          WidgetSize.SMALL to listOf(158f to 158f, 175f to 200f),
          WidgetSize.MEDIUM to listOf(338f to 158f, 370f to 200f, 320f to 150f),
          WidgetSize.LARGE to listOf(338f to 354f, 370f to 420f),
      )

  private fun draw(name: String, kind: WidgetKind, size: WidgetSize, content: WidgetContent,
      snapshot: WidgetSnapshot, controls: AyahControls = AyahControls()) {
    sizes.getValue(size).forEachIndexed { index, (width, height) ->
      val picture =
          PremiumPainter(context, size, width, height, WidgetTexts(context, snapshot))
              .draw(kind, content, controls)
      // Display size (xxhdpi), or the memory limit.
      val scale = minOf(3f, MockupCanvas.MAX_PICTURE_PX / maxOf(width, height))
      assertEquals((width * scale).toInt(), picture.bitmap.width)
      assertTrue(name, picture.description.isNotBlank())
      for (button in picture.buttons) {
        // Comfortable targets inside the widget. Medium dots have less room.
        val area = button.area
        assertTrue("$name ${button.action}", width - area.left - area.right >= 44)
        assertTrue("$name ${button.action}", height - area.top - area.bottom >= 24)
        assertTrue("$name ${button.action}", area.left >= 0 && area.top >= 0 && area.right >= 0 && area.bottom >= 0)
      }
      File(folder, "${name}_${size.name.lowercase()}_$index.png").outputStream().use {
        picture.bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
      }
    }
  }

  @Test
  fun drawEveryWidget() {
    val now = System.currentTimeMillis()
    for (rtl in listOf(false, true)) {
      val snapshot = mockup(rtl, now)
      val language = if (rtl) "ar" else "en"
      val today = LocalDay.parse("2026-12-24")!!
      for (size in WidgetSize.entries) {
        if (size != WidgetSize.SMALL) {
          draw("${language}_prayer", WidgetKind.PRAYER, size,
              WidgetContent.resolve(WidgetKind.PRAYER, size, snapshot, TapContent(), now), snapshot)
          for (ayah in snapshot.ayahs) {
            draw("${language}_ayah_${ayah.day}", WidgetKind.AYAH, size, WidgetContent.Verse(ayah), snapshot,
                AyahControls(audio = AyahAudioState.entries[(ayah.day % 3).toInt()]))
          }
        }
        draw("${language}_tasbih", WidgetKind.TASBIH, size,
            WidgetContent.Beads(TasbihState.of(snapshot.tasbih!!, TapContent(), today)!!), snapshot)
        if (size != WidgetSize.LARGE) {
          for (days in listOf(0, 1, 22, 104, 1234)) {
            draw("${language}_streak_$days", WidgetKind.STREAK, size,
                WidgetContent.Flames(
                    StreakState.of(days, LocalDay.parse("2026-12-23"), today),
                    if (rtl) "يومًا متتاليًا" else "Streak days"),
                snapshot)
          }
        }
        if (size == WidgetSize.MEDIUM) {
          // Every colour of the week row: Monday completed then skipped, today not done.
          draw("${language}_streak_interrupted", WidgetKind.STREAK, size,
              WidgetContent.Flames(
                  StreakState.of(1, LocalDay.parse("2026-12-23"), today, listOf(LocalDay.parse("2026-12-21")!!)),
                  if (rtl) "يوم متتالٍ" else "Streak day"),
              snapshot)
        }
        draw("${language}_locked", WidgetKind.TASBIH, size, WidgetContent.Locked, snapshot)
        draw("${language}_refresh", WidgetKind.STREAK, size, WidgetContent.Refresh, snapshot)
      }
    }
  }

  /** Locked and "Open Nour" views say nothing about the user and have no button. */
  @Test
  fun stateViewsHaveNoButton() {
    val texts = WidgetTexts(context, mockup(false, 0))
    for (kind in WidgetKind.entries) {
      for (content in listOf(WidgetContent.Locked, WidgetContent.Refresh)) {
        val picture = PremiumPainter(context, WidgetSize.LARGE, 338f, 354f, texts).draw(kind, content)
        assertTrue(picture.buttons.isEmpty() && picture.countdown == null)
      }
    }
  }

  private fun mockup(rtl: Boolean, now: Long): WidgetSnapshot {
    val names =
        if (rtl) listOf("الفجر", "الظهر", "العصر", "المغرب", "العشاء")
        else listOf("Fajr", "Duhr", "Asr", "Maghrib", "Isha")
    val times = listOf("05:03", "13:54", "17:54", "21:14", "22:30")
    val verses = JSONArray(File("../../test/fixtures/home_widgets/ayah_texts.json").readText())
    val dhikrs =
        listOf(
            Triple("سُبْحَانَ اللَّهِ", "SubhanAllah", 100 to 32),
            Triple("الْحَمْدُ لِلَّهِ", "Alhamdulilah", 100 to 100),
            Triple("اللَّهُ أَكْبَرُ", "Allahu Akbar", 100 to 33),
            Triple("لَا إِلَٰهَ إِلَّا اللَّهُ", "La ilaha illallah", 33 to 0))
    return WidgetSnapshot(
        rtl = rtl,
        strings =
            if (rtl)
                mapOf(
                    "nextPrayer" to "الصلاة القادمة", "sunrise" to "الشروق", "jumua" to "الجمعة",
                    "ayahTitle" to "آية اليوم", "tasbihTitle" to "تسبيح اليوم",
                    "weekTitle" to "هذا الأسبوع", "mashallah" to "ما شاء الله!",
                    "relight" to "أشعل شعلتك من جديد", "readAyah" to "اقرأ آية اليوم",
                    "unlockCta" to "افتح مع Premium", "refreshCta" to "افتح Nour",
                    "refreshOtherTitle" to "هذه الأداة تحتاج إلى تحديث")
            else emptyMap(),
        dayLetters =
            if (rtl) listOf("ن", "ث", "ر", "خ", "ج", "س", "ح") else listOf("M", "T", "W", "T", "F", "S", "S"),
        dayNames = List(7) { "Day $it" },
        premium = WidgetSnapshot.Premium(true, null, false),
        prayers =
            WidgetSnapshot.Slot.entries.mapIndexed { index, slot ->
              WidgetSnapshot.Prayer(
                  slot, names[index], now + 1_821_000 + index * 14_400_000L, times[index], 10, 0, false,
                  "2026-12-24")
            },
        mosque = WidgetSnapshot.Mosque(if (rtl) "مسجد النور" else "Annour Center Mulhouse", null),
        days =
            listOf(
                WidgetSnapshot.Day(
                    "2026-12-24", if (rtl) "الأحد 18 صفر" else "Sun, 18 Safar", "06:28", "14:00")),
        ayahs =
            List(verses.length()) {
              val verse = verses.getJSONObject(it)
              WidgetSnapshot.Ayah(
                  it.toLong(), verse.getString("reference"), verse.getString("arabic"),
                  if (rtl) null else verse.getString("translation"), if (rtl) null else "x",
                  "https://cdn.islamic.network/1.mp3")
            },
        tasbih =
            WidgetSnapshot.Tasbih(
                "2026-12-24", "s",
                dhikrs.mapIndexed { index, (arabic, name, count) ->
                  WidgetSnapshot.Tasbih.Item(
                      index + 1, arabic, name, count.first,
                      if (rtl) "من ${count.first}" else "of ${count.first}", count.second)
                },
                emptySet()),
    )
  }
}
