package com.nourcommunity.nour.widgets

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import com.nourcommunity.nour.R
import java.io.File
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

enum class WidgetButton { ADD, NEXT_DHIKR, TOGGLE_TEXT, PLAY }

/** A drawn widget: the picture, its spoken text, and where the live views go. */
class WidgetPicture(
    val bitmap: Bitmap,
    val description: String,
    /** Distances from the edges, in dp. */
    val buttons: List<Button> = emptyList(),
    val countdown: Countdown? = null,
) {
  class Button(val action: WidgetButton, val area: RectF, val description: String)

  class Countdown(val until: Long, val area: RectF, val textSizeDp: Float)
}

/** State of the ayah buttons, kept on the device. */
data class AyahControls(
    val showsTransliteration: Boolean = false,
    val audio: AyahAudioState = AyahAudioState.IDLE,
)

/**
 * Draws the Premium widgets (§5–§7) in the pixels of the mockups. Where a launcher gives more
 * height than the mockup, the space goes between the groups.
 */
class PremiumPainter(
    private val context: Context,
    private val size: WidgetSize,
    widthDp: Float,
    heightDp: Float,
    private val texts: WidgetTexts,
) {
  private val c =
      when (size) {
        WidgetSize.SMALL -> MockupCanvas(context, widthDp, heightDp, 217f, 217f, texts.rtl)
        // Launchers' 4×2 cells are often narrower than an iPhone's medium widget.
        WidgetSize.MEDIUM -> MockupCanvas(context, widthDp, heightDp, 410f, 205f, texts.rtl)
        WidgetSize.LARGE -> MockupCanvas(context, widthDp, heightDp, 433f, 440f, texts.rtl)
      }

  fun draw(
      kind: WidgetKind,
      content: WidgetContent,
      controls: AyahControls = AyahControls(),
  ): WidgetPicture =
      when (content) {
        is WidgetContent.Prayers ->
            if (size == WidgetSize.MEDIUM) prayerMedium(content.day) else prayerLarge(content.day)
        is WidgetContent.Verse -> ayah(content.ayah, controls)
        is WidgetContent.Beads ->
            when (size) {
              WidgetSize.SMALL -> tasbihSmall(content.state)
              WidgetSize.MEDIUM -> tasbihMedium(content.state)
              WidgetSize.LARGE -> tasbihLarge(content.state)
            }
        is WidgetContent.Flames ->
            if (size == WidgetSize.SMALL) streakSmall(content) else streakMedium(content)
        WidgetContent.Locked -> state(texts.unlockTitle(kind), texts.unlockCta, locked = true)
        WidgetContent.Refresh -> state(texts.refreshTitle(kind), texts.refreshCta, locked = false)
      }

  private fun picture(
      description: String,
      buttons: List<WidgetPicture.Button> = emptyList(),
      countdown: WidgetPicture.Countdown? = null,
  ) = WidgetPicture(c.bitmap, description, buttons, countdown)

  /** Edges distances of [rect], in dp. */
  private fun insets(rect: RectF) =
      RectF(rect.left * c.unit, rect.top * c.unit, (c.w - rect.right) * c.unit, (c.h - rect.bottom) * c.unit)

  /** Title at the start, detail at the end. */
  private fun header(title: String, detail: String, inset: Float, color: Int, detailFirst: Boolean) {
    val room = c.w - 2 * inset - 12
    val paint = c.paint(16f, color)
    val titlePaint = c.paint(16f, WidgetTokens.textParagraph)
    if (detailFirst) {
      val used = c.text(detail, inset, HEADER, paint, room * 0.6f, Side.END)
      c.text(title, inset, HEADER, titlePaint, room - used)
    } else {
      val used = c.text(title, inset, HEADER, titlePaint, room * 0.6f)
      c.text(detail, inset, HEADER, paint, room - used, Side.END)
    }
  }

  // ── Prayer (§5.3, §5.4) ───────────────────────────────────────────────────

  private fun spoken(day: PrayerDay): String =
      (listOf(texts.nextPrayer, day.next.name, day.next.label) +
              day.prayers.map { "${it.name} ${it.label}" })
          .joinToString(", ")

  private fun prayerMedium(day: PrayerDay): WidgetPicture {
    c.premiumBackground()
    header(texts.nextPrayer, day.mosque?.name.orEmpty(), 27f, WidgetTokens.textParagraph, false)

    val chipTop = c.h - 72
    val cy = (HEADER + 8 + chipTop) / 2
    val used = c.time(day.next, 27f, cy, 31f, 16f, Color.WHITE, Side.END)
    c.text(day.next.name, 27f, cy, c.paint(32f, Color.WHITE, MockupCanvas.MEDIUM), c.w - 66 - used)

    val gap = 4f
    val width = (c.w - 28 - 4 * gap) / 5
    day.prayers.forEachIndexed { index, prayer ->
      val start = 14 + index * (width + gap)
      val chip = c.rect(start, chipTop, width, 54f)
      val next = prayer.slot == day.next.slot
      if (next) {
        c.cropped(c.decode(artworkOf(prayer.slot)), chip, 8f)
        c.round(chip, 8f, c.fill(Color.argb(102, 0, 0, 0)))
      } else {
        c.round(chip, 8f, c.fill(WidgetTokens.white(0.06f)))
      }
      val room = width - 16
      c.text(prayer.name, start + 9, chipTop + 17, c.paint(13f, WidgetTokens.white(if (next) 1f else 0.8f)), room)
      c.text(prayer.label, start + 9, chipTop + 37, c.paint(17f, Color.WHITE, MockupCanvas.MEDIUM), room)
    }
    return picture(spoken(day))
  }

  private fun prayerLarge(day: PrayerDay): WidgetPicture {
    c.premiumBackground()

    // Mosque and date
    val muted = { c.paint(15.5f, WidgetTokens.textParagraph) }
    val date = day.day?.dateLabel.orEmpty()
    val used = c.text(date, 26f, 36f, muted(), c.w * 0.5f, Side.END)
    day.mosque?.let { mosque ->
      logo(mosque.logoFile, c.rect(26f, 21f, 30f, 30f))
      c.text(mosque.name, 66f, 36f, muted(), c.w - 66 - 26 - 12 - used)
    }

    // Rows, from the bottom
    val rowsTop = c.h - 246
    val iqamaRoom = if (day.prayers.any { it.iqama > 0 }) 30f else null
    var countdown = RectF()
    day.prayers.forEachIndexed { index, prayer ->
      val top = rowsTop + index * 38
      val cy = top + 18
      val next = prayer.slot == day.next.slot
      val color = if (next) WidgetTokens.textYellow else Color.WHITE
      if (next) {
        countdown = c.rect(26f, top, c.w - 52, 36f)
        c.round(countdown, 5f, c.fill(WidgetTokens.yellow(0.16f)))
      }
      val time = c.time(prayer, 36f, cy, 17.5f, 16f, color, Side.END, iqamaRoom)
      c.text(prayer.name, 36f, cy, c.paint(17.5f, color, MockupCanvas.MEDIUM), c.w - 84 - time - if (next) 80 else 0)
    }

    // Next prayer, centred between the header and the rows
    val middle = (54 + rowsTop) / 2
    c.text(texts.nextPrayer, c.w / 2, middle - 42, c.paint(15f, WidgetTokens.textParagraph), c.w - 60, Side.CENTER)
    c.text(day.next.name, c.w / 2, middle - 10, c.paint(30f, Color.WHITE, MockupCanvas.MEDIUM), c.w - 60, Side.CENTER)
    c.time(day.next, 0f, middle + 32, 30f, 15f, Color.WHITE, Side.CENTER)

    // Isolates keep `06:28` in order inside an Arabic or Urdu line.
    fun line(name: String, time: String) = "$name \u2066$time\u2069"
    day.day?.sunrise?.let { c.text(line(texts.sunrise, it), 36f, c.h - 34, muted(), c.w / 2 - 44) }
    day.day?.jumua?.let { c.text(line(texts.jumua, it), 36f, c.h - 34, muted(), c.w / 2 - 44, Side.END) }

    return picture(
        spoken(day),
        countdown = WidgetPicture.Countdown(day.next.at, insets(countdown), 15f * c.unit),
    )
  }

  /** Logo stored by the app, or a neutral symbol. */
  private fun logo(file: String?, rect: RectF) {
    val bitmap = file?.let { BitmapFactory.decodeFile(File(widgetsFolder(context), it).path) }
    if (bitmap != null) return c.cropped(bitmap, rect, 5.5f)
    c.round(rect, 5.5f, c.fill(WidgetTokens.white(0.08f)))
    moon(RectF(rect).apply { inset(6f, 6f) })
  }

  private fun moon(rect: RectF) {
    val drawable = checkNotNull(context.getDrawable(R.drawable.widget_moon))
    c.canvas.save()
    c.canvas.translate(rect.left, rect.top)
    c.canvas.scale(rect.width() / 100, rect.height() / 100)
    drawable.setBounds(0, 0, 100, 100)
    drawable.draw(c.canvas)
    c.canvas.restore()
  }

  // ── Ayah (§5.5) ───────────────────────────────────────────────────────────

  private fun ayah(ayah: WidgetSnapshot.Ayah, controls: AyahControls): WidgetPicture {
    val large = size == WidgetSize.LARGE
    c.premiumBackground()
    header(texts.ayahTitle, ayah.reference, if (large) 20f else 27f, WidgetTokens.textYellow, true)

    val hasChoice = ayah.translation != null && ayah.transliteration != null
    val secondary =
        if (hasChoice && controls.showsTransliteration) ayah.transliteration
        else ayah.translation?.let { "“$it”" } ?: ayah.transliteration
    val top = 48f
    val bottom = c.h - if (large) 64 else 18
    val width = c.w - 40
    val pitch = MockupCanvas.arabicPitch(ayah.arabic)
    fun arabic(dp: Float) = c.arabicLayout(ayah.arabic, width, dp / c.unit)
    fun translation(dp: Float) =
        c.layout(
            secondary.orEmpty(), width,
            c.paint(1f, Color.WHITE, MockupCanvas.MEDIUM).apply { textSize = dp / c.unit })

    val fit =
        AyahFit.resolve(
            height = bottom - top,
            maxArabic = (if (large) 35f else 43f) * c.unit,
            maxTranslation = (if (large) 20f else 18f) * c.unit,
            arabicHeight = { arabic(it).lineCount * it / c.unit * pitch },
            translationHeight =
                if (secondary == null) null else { size -> translation(size).height.toFloat() },
        )
    if (fit != null) {
      val first = arabic(fit.arabic)
      val second = fit.translation?.let(::translation)
      val gap = if (second == null) 0f else AyahFit.gap(fit.arabic) / c.unit
      val firstHeight = first.lineCount * fit.arabic / c.unit * pitch
      val y = (top + bottom - firstHeight - gap - (second?.height ?: 0)) / 2
      // The layout keeps the font's full height around its lines.
      c.draw(first, y + (firstHeight - first.height) / 2)
      second?.let { c.draw(it, y + firstHeight + gap) }
    } else {
      val middle = (top + bottom) / 2
      c.text(ayah.reference, c.w / 2, middle - 20, c.paint(28f, WidgetTokens.textYellow, MockupCanvas.MEDIUM), width, Side.CENTER)
      c.text(texts.readAyah, c.w / 2, middle + 18, c.paint(18f, Color.WHITE, MockupCanvas.MEDIUM), width, Side.CENTER)
    }

    val spoken =
        if (fit == null) "${texts.ayahTitle}, ${ayah.reference}. ${texts.readAyah}"
        else
            listOfNotNull(
                    texts.ayahTitle, ayah.reference, ayah.arabic,
                    if (fit.translation == null) null else secondary)
                .joinToString(". ")
    return picture(spoken, if (large) ayahButtons(ayah, controls, hasChoice) else emptyList())
  }

  private fun ayahButtons(
      ayah: WidgetSnapshot.Ayah,
      controls: AyahControls,
      hasChoice: Boolean,
  ): List<WidgetPicture.Button> = buildList {
    val y = c.h - 58
    val playable = AyahAudioService.url(ayah.audioUrl) != null
    if (hasChoice) {
      val end = if (playable) 80f else 20f
      c.text("Aa", end + 28, y + 19, c.paint(23f, Color.WHITE), 50f, Side.END)
      add(
          WidgetPicture.Button(
              WidgetButton.TOGGLE_TEXT,
              insets(c.rect(c.w - end - 76, y - 8, 70f, 54f)),
              if (controls.showsTransliteration) texts.showTranslation else texts.showTransliteration,
          )
      )
    }
    if (playable) {
      val rect = c.rect(c.w - 66, y, 46f, 38f)
      c.round(
          rect, 11f,
          c.gold(rect).apply { if (controls.audio == AyahAudioState.UNAVAILABLE) alpha = 115 })
      playSymbol(controls.audio, rect.centerX(), rect.centerY())
      add(
          WidgetPicture.Button(
              WidgetButton.PLAY,
              insets(c.rect(c.w - 74, y - 8, 62f, 54f)),
              when (controls.audio) {
                AyahAudioState.IDLE -> texts.playAyah
                AyahAudioState.PLAYING -> texts.pauseAyah
                AyahAudioState.UNAVAILABLE -> texts.audioUnavailable
              },
          )
      )
    }
  }

  /** Never mirrored. */
  private fun playSymbol(audio: AyahAudioState, x: Float, y: Float) {
    val white = c.fill()
    when (audio) {
      AyahAudioState.IDLE ->
          c.canvas.drawPath(
              Path().apply {
                moveTo(x - 6, y - 9)
                lineTo(x + 9, y)
                lineTo(x - 6, y + 9)
                close()
              },
              white,
          )
      AyahAudioState.PLAYING -> {
        c.round(RectF(x - 7, y - 8, x - 2, y + 8), 1.5f, white)
        c.round(RectF(x + 2, y - 8, x + 7, y + 8), 1.5f, white)
      }
      // A muted speaker
      AyahAudioState.UNAVAILABLE -> {
        c.canvas.drawPath(
            Path().apply {
              moveTo(x - 11, y - 4)
              lineTo(x - 6, y - 4)
              lineTo(x, y - 9)
              lineTo(x, y + 9)
              lineTo(x - 6, y + 4)
              lineTo(x - 11, y + 4)
              close()
            },
            white,
        )
        c.canvas.drawLine(x + 4, y - 4, x + 11, y + 4, c.stroke(Color.WHITE, 2f))
        c.canvas.drawLine(x + 11, y - 4, x + 4, y + 4, c.stroke(Color.WHITE, 2f))
      }
    }
  }

  // ── Tasbih (§6.2) ─────────────────────────────────────────────────────────

  private fun spoken(state: TasbihState): String {
    val row = state.selected
    return "${texts.tasbihTitle}, ${row.item.name}, ${row.round} ${row.item.ofLabel}"
  }

  private fun addButton(state: TasbihState, area: RectF): WidgetPicture.Button {
    val row = state.selected
    return WidgetPicture.Button(
        WidgetButton.ADD, insets(area),
        "${row.item.name}, ${row.round} ${row.item.ofLabel}, ${texts.addOne}")
  }

  /** Starts at the top and turns clockwise, in every language. */
  private fun ring(row: TasbihState.Row, cy: Float, side: Float, count: Float, label: Float): RectF {
    val beads = max(row.beadCount, 1)
    val bead = min(side * 0.092f, (PI * side / beads * 0.86).toFloat())
    val radius = (side - bead) / 2
    for (index in 0 until row.beadCount) {
      val angle = index * 2 * PI / beads
      c.bead(
          c.w / 2 + (sin(angle) * radius).toFloat(), cy - (cos(angle) * radius).toFloat(), bead,
          index < row.litBeads)
    }
    val room = side * 0.68f
    c.text(row.round.toString(), c.w / 2, cy - label * 0.45f, c.paint(count, Color.WHITE, MockupCanvas.MEDIUM), room, Side.CENTER)
    c.text(row.item.ofLabel, c.w / 2, cy + count * 0.58f, c.paint(label, WidgetTokens.textYellow), room, Side.CENTER)
    return RectF(c.w / 2 - side / 2, cy - side / 2, c.w / 2 + side / 2, cy + side / 2)
  }

  private fun arabic(row: TasbihState.Row, cy: Float) {
    val paint = c.arabicPaint(30f)
    c.text(row.item.arabic, c.w / 2, cy, paint, c.w - 60, Side.CENTER)
  }

  private fun name(row: TasbihState.Row, cy: Float) {
    c.text(row.item.name, c.w / 2, cy, c.paint(16.5f, WidgetTokens.textYellow, MockupCanvas.MEDIUM), c.w - 32, Side.CENTER)
  }

  /** One dot per dhikr, a longer one for the current dhikr. The button is larger than the dots. */
  private fun dots(state: TasbihState, cy: Float): WidgetPicture.Button? {
    val count = state.rows.size
    val width = 16 + (count - 1) * 12f
    var start = (c.w - width) / 2
    for (index in 0 until count) {
      val selected = index == state.selectedIndex
      val length = if (selected) 16f else 8f
      c.round(
          c.rect(start, cy - 4, length, 8f), 4f,
          c.fill(if (selected) WidgetTokens.gold else WidgetTokens.beadOff))
      start += length + 4
    }
    if (count < 2) return null
    return WidgetPicture.Button(
        WidgetButton.NEXT_DHIKR,
        insets(RectF(c.w / 2 - 75, cy - 17, c.w / 2 + 75, cy + 17)),
        texts.nextDhikr,
    )
  }

  private fun tasbihSmall(state: TasbihState): WidgetPicture {
    c.premiumBackground()
    c.text(texts.tasbihTitle, c.w / 2, 30f, c.paint(16f, WidgetTokens.textParagraph), c.w - 32, Side.CENTER)
    val ring = ring(state.selected, (44 + c.h - 54) / 2, 112f, 34f, 12f)
    name(state.selected, c.h - 36)
    return picture(spoken(state), listOf(addButton(state, ring)))
  }

  private fun tasbihMedium(state: TasbihState): WidgetPicture {
    c.premiumBackground()
    val row = state.selected
    val extra = c.h - 205
    // `16` in white, `of 33` in gold
    val room = c.w * 0.4f
    val used = c.text(row.item.ofLabel, 27f, HEADER, c.paint(16f, WidgetTokens.textYellow), room, Side.END)
    val count = c.text(row.round.toString(), 27 + used + 5, HEADER, c.paint(16f, Color.WHITE, MockupCanvas.MEDIUM), 60f, Side.END)
    c.text(texts.tasbihTitle, 27f, HEADER, c.paint(16f, WidgetTokens.textParagraph), c.w - 54 - used - count - 17)

    arabic(row, 71 + extra * 0.35f)
    name(row, 109 + extra * 0.35f)

    val y = 144 + extra * 0.7f
    val step = (c.w - 54) / max(row.beadCount, 1)
    val bead = min(step * 0.96f, 13f)
    for (index in 0 until row.beadCount) {
      val x = 27 + step * (index + 0.5f)
      c.bead(if (c.rtl) c.w - x else x, y, bead, index < row.litBeads)
    }
    val next = dots(state, c.h - 25)
    return picture(
        spoken(state),
        listOfNotNull(addButton(state, RectF(20f, y - 20, c.w - 20, y + 20)), next),
    )
  }

  private fun tasbihLarge(state: TasbihState): WidgetPicture {
    c.premiumBackground()
    val row = state.selected
    c.text(texts.tasbihTitle, 20f, HEADER, c.paint(16f, WidgetTokens.textParagraph), c.w - 40)
    arabic(row, 64f)
    name(row, 101f)

    val rowsTop = c.h - 26 - (state.visible.size * 42 - 10)
    val dotsY = rowsTop - 24
    val ring = ring(row, (112 + dotsY - 12) / 2, 136f, 40f, 14f)
    val next = dots(state, dotsY)

    state.visible.forEachIndexed { index, dhikr ->
      val top = rowsTop + index * 42
      val counted = min(dhikr.total, dhikr.item.target)
      val used =
          c.text(
              "\u2066$counted / ${dhikr.item.target}\u2069", 20f, top + 9,
              c.paint(15.5f, WidgetTokens.textParagraph), c.w / 2, Side.END)
      c.text(
          dhikr.item.name, 20f, top + 9,
          c.paint(15.5f, if (dhikr.completed) Color.WHITE else WidgetTokens.textYellow),
          c.w - 52 - used)
      val width = c.w - 40
      c.round(c.rect(20f, top + 24, width, 8f), 4f, c.fill(WidgetTokens.white(0.3f)))
      if (dhikr.progress > 0) {
        c.round(
            c.rect(20f, top + 24, max(8f, width * dhikr.progress), 8f), 4f,
            c.fill(if (dhikr.completed) WidgetTokens.pastelGreen else WidgetTokens.gold))
      }
    }
    val rows =
        state.visible.joinToString(", ") { "${it.item.name} ${min(it.total, it.item.target)} / ${it.item.target}" }
    return picture("${spoken(state)}. $rows", listOfNotNull(addButton(state, ring), next))
  }

  // ── Streak (§7) ───────────────────────────────────────────────────────────

  /** Position on the mockups, cut by the corner. In Arabic and Urdu it moves to the other corner
   * but keeps its shape. */
  private fun artwork(id: Int, width: Float, height: Float, end: Float, bottom: Float) =
      c.image(id, c.rect(c.w - end - width, c.h - bottom - height, width, height))

  private fun streakSmall(content: WidgetContent.Flames): WidgetPicture {
    c.premiumBackground()
    val days = content.state.days
    when (content.state.artwork) {
      StreakState.Artwork.EMBERS -> artwork(R.drawable.widget_streak_embers, 73f, 166f, 14f, 6f)
      StreakState.Artwork.FLAME -> artwork(R.drawable.widget_streak_flame, 172f, 224f, -48f, -58f)
      StreakState.Artwork.FLAMES -> artwork(R.drawable.widget_streak_flames, 205f, 190f, -34f, -40f)
    }
    val title = if (days == 0) texts.relight else texts.mashallah
    c.text(title, 21f, 30f, c.paint(16f, WidgetTokens.textParagraph), c.w - 42)
    // Without a streak the number leaves its place to the smoke.
    val y = if (days == 0) c.h - 70 else 71f
    number(content, y, 50f, c.w - 42)
    return picture("$title, $days ${content.label}")
  }

  private fun number(content: WidgetContent.Flames, y: Float, size: Float, room: Float) {
    val start = if (this.size == WidgetSize.MEDIUM) 27f else 21f
    c.text(content.state.days.toString(), start, y, c.paint(size, WidgetTokens.textYellow, MockupCanvas.BOLD), room)
    c.text(content.label, start, y + size * 0.78f, c.paint(16f, WidgetTokens.textYellow, MockupCanvas.MEDIUM), room * 0.75f)
  }

  private fun streakMedium(content: WidgetContent.Flames): WidgetPicture {
    c.premiumBackground()
    val days = content.state.days
    if (days == 0) artwork(R.drawable.widget_streak_embers, 49f, 112f, 46f, 90f)
    else artwork(R.drawable.widget_streak_flames, 252f, 234f, -50f, -44f)

    val title = if (days == 0) texts.relight else texts.weekTitle
    c.text(title, 27f, 29f, c.paint(16f, WidgetTokens.textParagraph), c.w - 54)
    number(content, 64 + (c.h - 205) * 0.4f, 44f, c.w * 0.55f)

    val pill = c.rect(27f, c.h - 87, c.w - 54, 66f)
    c.round(pill, 16f, c.fill(Color.argb(235, 0x10, 0x10, 0x10)))
    c.round(RectF(pill).apply { inset(0.5f, 0.5f) }, 16f, c.stroke(WidgetTokens.white(0.3f), 1f))
    val step = (c.w - 74) / 7
    val radius = min(21f, step * 0.44f)
    content.state.week.forEachIndexed { index, state ->
      val x = 37 + step * (index + 0.5f)
      day(texts.dayLetters[index], state, x, c.h - 54, radius)
    }
    val week =
        content.state.week.mapIndexed { index, state -> "${texts.dayNames[index]}, ${texts.day(state)}" }
    return picture((listOf("$title, $days ${content.label}") + week).joinToString(". "))
  }

  /** `UIStreakDay`: a filled day, or an outline only. */
  private fun day(letter: String, state: StreakState.DayState, x: Float, y: Float, radius: Float) {
    val color =
        when (state) {
          StreakState.DayState.VALIDATED -> WidgetTokens.dayValidated
          StreakState.DayState.INTERRUPTED -> WidgetTokens.gold
          StreakState.DayState.ACTUAL -> Color.WHITE
          StreakState.DayState.MISSED -> WidgetTokens.dayMissed
          StreakState.DayState.UPCOMING -> WidgetTokens.white(0.3f)
        }
    val cx = if (c.rtl) c.w - x else x
    c.canvas.drawCircle(cx, y, radius, c.stroke(color, 1.2f))
    if (state != StreakState.DayState.MISSED && state != StreakState.DayState.UPCOMING) {
      c.canvas.drawCircle(cx, y, radius - 5, c.fill(color))
    }
    val letterColor = if (state == StreakState.DayState.ACTUAL) Color.BLACK else Color.WHITE
    c.text(letter, x, y, c.paint(17f, letterColor, MockupCanvas.MEDIUM), radius * 1.6f, Side.CENTER)
  }

  // ── State views (base guide §8.2, §8.3) ───────────────────────────────────

  private fun state(title: String, cta: String, locked: Boolean): WidgetPicture {
    if (locked) {
      c.background(
          LinearGradient(
              0f, 0f, c.w, c.h, WidgetTokens.bannerStart, WidgetTokens.bannerEnd, Shader.TileMode.CLAMP))
    } else {
      c.background(c.vertical(WidgetTokens.bgSurface, WidgetTokens.bgPrimary))
    }
    fun icon(rect: RectF) {
      if (!locked) return moon(rect)
      val crown = c.decode(R.drawable.widget_premium_crown)
      val height = rect.width() * crown.height / crown.width
      c.canvas.drawBitmap(
          crown, null, RectF(rect.left, rect.centerY() - height / 2, rect.right, rect.centerY() + height / 2),
          c.fill())
    }
    fun button(rect: RectF, start: Float, size: Float) {
      c.round(rect, rect.height() / 2, if (locked) c.gold(rect) else c.fill(WidgetTokens.yellow(0.14f)))
      val color = if (locked) Color.BLACK else WidgetTokens.textYellow
      c.text(cta, start, rect.centerY(), c.paint(size, color, MockupCanvas.MEDIUM), rect.width() - 20, Side.CENTER)
    }
    fun title(top: Float, bottom: Float, width: Float, size: Float, start: Float?) {
      var textSize = size
      var layout = c.layout(title, width, c.paint(textSize, Color.WHITE, MockupCanvas.MEDIUM))
      while ((layout.lineCount > 3 || layout.height > bottom - top) && textSize > size * 0.6f) {
        textSize *= 0.93f
        layout = c.layout(title, width, c.paint(textSize, Color.WHITE, MockupCanvas.MEDIUM))
      }
      c.canvas.save()
      val left = if (start == null) (c.w - width) / 2 else c.rect(start, 0f, width, 0f).left
      c.canvas.translate(left, (top + bottom - layout.height) / 2)
      layout.draw(c.canvas)
      c.canvas.restore()
    }

    if (size == WidgetSize.MEDIUM) {
      val middle = c.h / 2
      icon(c.rect(36f, middle - 32, 64f, 64f))
      val width = c.w - 130 - 30
      title(middle - 72, middle + 4, width, 21f, 130f)
      button(c.rect(130f, middle + 18, width, 38f), 130 + width / 2, 17f)
    } else {
      // The small layout, in the centre and a little bigger in the large widget.
      val side = if (size == WidgetSize.LARGE) 260f else c.w
      val x = (c.w - side) / 2
      val height = if (size == WidgetSize.LARGE) 260f else c.h
      val y = (c.h - height) / 2
      icon(RectF(c.w / 2 - side * 0.1f, y + side * 0.1f, c.w / 2 + side * 0.1f, y + side * 0.3f))
      val buttonTop = y + height - side * 0.27f
      title(y + side * 0.33f, buttonTop - 6, side * 0.84f, side * 0.09f, null)
      button(RectF(x + side * 0.1f, buttonTop, x + side * 0.9f, buttonTop + side * 0.17f), c.w / 2, side * 0.076f)
    }
    return picture("$title. $cta")
  }

  private companion object {
    /** Centre of the first line. */
    const val HEADER = 31f
  }
}

/** Files written for the widgets (mosque logo). */
fun widgetsFolder(context: Context): File = File(context.filesDir, "widgets")

fun artworkOf(slot: WidgetSnapshot.Slot): Int =
    when (slot) {
      WidgetSnapshot.Slot.fajr -> R.drawable.widget_prayer_fajr
      WidgetSnapshot.Slot.dhuhr -> R.drawable.widget_prayer_dhuhr
      WidgetSnapshot.Slot.asr -> R.drawable.widget_prayer_asr
      WidgetSnapshot.Slot.maghrib -> R.drawable.widget_prayer_maghrib
      WidgetSnapshot.Slot.isha -> R.drawable.widget_prayer_isha
    }
