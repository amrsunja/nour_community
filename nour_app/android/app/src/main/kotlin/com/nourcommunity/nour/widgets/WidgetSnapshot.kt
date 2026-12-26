package com.nourcommunity.nour.widgets

import org.json.JSONException
import org.json.JSONObject

/**
 * The JSON document written by the Flutter app (docs/HOME_WIDGETS_IMPLEMENTATION.md §4.2).
 * Flutter decides, native draws: no prayer time, translation or access rule is computed here.
 */
data class WidgetSnapshot(
    val rtl: Boolean,
    val strings: Strings,
    /** Null until the app got a first answer from the server. */
    val premium: Premium?,
    /** Sorted by [Prayer.at]. */
    val prayers: List<Prayer>,
) {
  data class Strings(
      val nextPrayer: String,
      val unlockTitle: String,
      val unlockCta: String,
      val refreshTitle: String,
      val refreshCta: String,
  )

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
        val strings = root.getJSONObject("strings")
        val premium = root.optJSONObject("premium")
        val prayers = root.getJSONArray("prayers")
        WidgetSnapshot(
            rtl = root.getBoolean("rtl"),
            strings =
                Strings(
                    nextPrayer = strings.getString("nextPrayer"),
                    unlockTitle = strings.getString("unlockTitle"),
                    unlockCta = strings.getString("unlockCta"),
                    refreshTitle = strings.getString("refreshTitle"),
                    refreshCta = strings.getString("refreshCta"),
                ),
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
                  )
                },
        )
      } catch (e: JSONException) {
        null
      } catch (e: IllegalArgumentException) {
        null
      }
    }
  }
}
