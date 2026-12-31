package com.nourcommunity.nour.widgets

import android.annotation.SuppressLint
import android.content.Context
import java.util.UUID
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/** Tasbih taps not yet known by the server, and the dhikr chosen in the widget (§6.4). */
data class TapContent(
    val batches: List<Batch> = emptyList(),
    val selected: Int? = null,
    /** [selected] is only valid that day. */
    val selectedDay: String? = null,
) {
  data class Batch(
      val id: String,
      val session: String,
      val dhikrId: Int,
      val day: String,
      val count: Int,
      /** Being sent: later taps go into a new batch. */
      val closed: Boolean,
  )

  /** One tap on the selected dhikr, moving on at the end of a round. */
  fun tap(tasbih: WidgetSnapshot.Tasbih, today: LocalDay): TapContent {
    val state = TasbihState.of(tasbih, this, today) ?: return this
    val id = state.selected.item.id
    val open =
        batches.indexOfFirst {
          !it.closed && it.session == tasbih.session && it.dhikrId == id && it.day == today.text
        }
    val updated =
        if (open >= 0) batches.mapIndexed { i, b -> if (i == open) b.copy(count = b.count + 1) else b }
        else
        // Batches keep the order of their first tap.
        batches + Batch(UUID.randomUUID().toString(), tasbih.session, id, today.text, 1, false)
    return TapContent(updated, state.selectedAfterTap, today.text)
  }

  fun selectNext(tasbih: WidgetSnapshot.Tasbih, today: LocalDay): TapContent {
    val state = TasbihState.of(tasbih, this, today) ?: return this
    return copy(selected = state.nextDhikr, selectedDay = today.text)
  }

  /** Taps of another session can't be sent any more: erased. */
  fun close(session: String): TapContent =
      copy(batches = batches.filter { it.session == session }.map { it.copy(closed = true) })

  fun delete(ids: Set<String>): TapContent = copy(batches = batches.filter { it.id !in ids })

  fun encode(): String =
      JSONObject()
          .put(
              "batches",
              JSONArray(
                  batches.map {
                    JSONObject()
                        .put("id", it.id)
                        .put("session", it.session)
                        .put("dhikrId", it.dhikrId)
                        .put("day", it.day)
                        .put("count", it.count)
                        .put("closed", it.closed)
                  }
              ),
          )
          .put("selected", selected)
          .put("selectedDay", selectedDay)
          .toString()

  companion object {
    fun decode(json: String?): TapContent {
      if (json == null) return TapContent()
      return try {
        val root = JSONObject(json)
        val rows = root.getJSONArray("batches")
        TapContent(
            batches =
                List(rows.length()) {
                  val row = rows.getJSONObject(it)
                  Batch(
                      id = row.getString("id"),
                      session = row.getString("session"),
                      dhikrId = row.getInt("dhikrId"),
                      day = row.getString("day"),
                      count = row.getInt("count"),
                      closed = row.getBoolean("closed"),
                  )
                },
            selected = if (root.isNull("selected")) null else root.getInt("selected"),
            selectedDay = if (root.isNull("selectedDay")) null else root.getString("selectedDay"),
        )
      } catch (e: JSONException) {
        TapContent()
      }
    }
  }
}

/**
 * The only writer of the taps. The widgets and the app share one process: a lock is enough. Written
 * synchronously, because a broadcast receiver can be killed as soon as it returns.
 */
object TapStore {
  private const val FILE = "nour_widgets_taps"
  private const val KEY = "taps"

  private fun prefs(context: Context) = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)

  @Synchronized
  fun read(context: Context): TapContent = TapContent.decode(prefs(context).getString(KEY, null))

  /** False when the storage refused the write: nothing was counted. */
  @SuppressLint("ApplySharedPref")
  @Synchronized
  fun update(context: Context, change: (TapContent) -> TapContent): Boolean =
      prefs(context).edit().putString(KEY, change(read(context)).encode()).commit()

  /** Closes the open batches of [session] and returns them all, oldest first. */
  @Synchronized
  fun close(context: Context, session: String): List<TapContent.Batch> {
    check(update(context) { it.close(session) }) { "taps not saved" }
    return read(context).batches
  }
}
