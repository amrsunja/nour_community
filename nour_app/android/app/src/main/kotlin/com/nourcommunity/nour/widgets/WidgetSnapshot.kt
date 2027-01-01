package com.nourcommunity.nour.widgets

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * The JSON document written by the Flutter app (docs/HOME_WIDGETS_IMPLEMENTATION.md §4.2).
 * Flutter decides, native draws: no prayer time, translation or access rule is computed here.
 */
data class WidgetSnapshot(
    val rtl: Boolean,
    /** Fixed texts, by the names of `WidgetText` in Dart. */
    val strings: Map<String, String>,
    /** Monday → Sunday. */
    val dayLetters: List<String>,
    val dayNames: List<String>,
    /** Null until the app got a first answer from the server. */
    val premium: Premium?,
    /** Sorted by [Prayer.at]. */
    val prayers: List<Prayer>,
    val mosque: Mosque? = null,
    val days: List<Day> = emptyList(),
    val ayahs: List<Ayah> = emptyList(),
    val tasbih: Tasbih? = null,
    val streak: Streak? = null,
) {
  data class Premium(
      val active: Boolean,
      /** Epoch milliseconds, null = no end date. */
      val accessUntil: Long?,
      val lockedOnExpiry: Boolean,
  )

  enum class Slot { fajr, dhuhr, asr, maghrib, isha }

  data class Prayer(
      val slot: Slot,
      val name: String,
      /** Epoch milliseconds. */
      val at: Long,
      val label: String,
      val iqama: Int,
      val utcOffsetMin: Int,
      /** Computed from the user's location, as opposed to a mosque schedule. */
      val computed: Boolean,
      /**
       * `YYYY-MM-DD` of the schedule day, linking the row to its [Day]. Null in documents written
       * before the Premium widgets.
       */
      val day: String?,
  )

  // Premium sections (docs/HOME_PREMIUM_WIDGETS_IMPLEMENTATION.md §4.2).

  data class Mosque(val name: String, val logoFile: String?)

  data class Day(val date: String, val dateLabel: String, val sunrise: String?, val jumua: String?)

  data class Ayah(
      /** Whole UTC days since 1970-01-01. */
      val day: Long,
      val reference: String,
      val arabic: String,
      val translation: String?,
      val transliteration: String?,
      val audioUrl: String?,
  )

  data class Tasbih(
      val date: String,
      val session: String,
      val items: List<Item>,
      val appliedBatches: Set<String>,
  ) {
    data class Item(
        val id: Int,
        val arabic: String,
        val name: String,
        val target: Int,
        val ofLabel: String,
        val count: Int,
    )
  }

  data class Streak(
      val days: Int,
      val lastCounted: String?,
      /** Completed days of the week. Empty in documents of older app versions. */
      val completed: List<String>,
      val label: String,
      val labelZero: String,
  )

  companion object {
    const val VERSION = 1
    const val STORAGE_KEY = "nour_widgets_snapshot"

    /** Null when missing, corrupt or written by another schema version. */
    fun decode(json: String?): WidgetSnapshot? {
      if (json == null) return null
      return try {
        val root = JSONObject(json)
        if (root.getInt("v") != VERSION) return null
        val strings = root.optJSONObject("strings") ?: JSONObject()
        val premium = root.optJSONObject("premium")
        val prayers = root.getJSONArray("prayers")
        WidgetSnapshot(
            rtl = root.optBoolean("rtl"),
            strings =
                strings.keys().asSequence().toList().mapNotNull { key ->
                  (strings.opt(key) as? String)?.let { key to it }
                }.toMap(),
            dayLetters = strings.optJSONArray("dayLetters").strings(),
            dayNames = strings.optJSONArray("dayNames").strings(),
            premium =
                premium?.let {
                  Premium(
                      active = it.getBoolean("active"),
                      accessUntil = if (it.isNull("accessUntil")) null else it.getLong("accessUntil"),
                      lockedOnExpiry = it.getString("onExpiry") == "locked",
                  )
                },
            prayers =
                List(prayers.length()) { index ->
                  val row = prayers.getJSONObject(index)
                  Prayer(
                      slot = Slot.valueOf(row.getString("slot")),
                      name = row.getString("name"),
                      at = row.getLong("at"),
                      label = row.getString("label"),
                      iqama = row.getInt("iqama"),
                      utcOffsetMin = row.getInt("utcOffsetMin"),
                      computed = row.getString("source") == "computed",
                      day = row.text("date"),
                  )
                },
            // A missing or unreadable section only affects the widget that needs it.
            mosque =
                section { root.optJSONObject("mosque")?.let { Mosque(it.getString("name"), it.text("logoFile")) } },
            days =
                section {
                  root.optJSONArray("days")?.map {
                    Day(it.getString("date"), it.getString("dateLabel"), it.text("sunrise"), it.text("jumua"))
                  }
                }.orEmpty(),
            ayahs =
                section {
                  root.optJSONArray("ayahs")?.map {
                    Ayah(
                        day = it.getLong("day"),
                        reference = it.getString("reference"),
                        arabic = it.getString("arabic"),
                        translation = it.text("translation"),
                        transliteration = it.text("transliteration"),
                        audioUrl = it.text("audioUrl"),
                    )
                  }
                }.orEmpty(),
            tasbih = section { root.optJSONObject("tasbih")?.let(::tasbih) },
            streak =
                section {
                  root.optJSONObject("streak")?.let {
                    Streak(
                        days = it.getInt("days"),
                        lastCounted = it.text("lastCounted"),
                        completed = it.optJSONArray("completed").strings(),
                        label = it.getString("label"),
                        labelZero = it.getString("labelZero"),
                    )
                  }
                },
        )
      } catch (e: JSONException) {
        null
      } catch (e: IllegalArgumentException) {
        null
      }
    }

    /** Also reads the shared test cases. */
    fun tasbih(json: JSONObject): Tasbih =
        Tasbih(
            date = json.getString("date"),
            session = json.getString("session"),
            items =
                json.getJSONArray("items").map {
                  Tasbih.Item(
                      id = it.getInt("id"),
                      arabic = it.getString("arabic"),
                      name = it.getString("name"),
                      target = it.getInt("target"),
                      ofLabel = it.getString("ofLabel"),
                      count = it.getInt("count"),
                  )
                },
            appliedBatches = json.optJSONArray("appliedBatches").strings().toSet(),
        )

    private inline fun <T> section(read: () -> T?): T? =
        try {
          read()
        } catch (e: JSONException) {
          null
        }

    private fun <T> JSONArray.map(read: (JSONObject) -> T): List<T> =
        List(length()) { read(getJSONObject(it)) }

    private fun JSONArray?.strings(): List<String> =
        if (this == null) emptyList() else List(length()) { getString(it) }

    private fun JSONObject.text(key: String): String? = if (isNull(key)) null else getString(key)
  }
}
