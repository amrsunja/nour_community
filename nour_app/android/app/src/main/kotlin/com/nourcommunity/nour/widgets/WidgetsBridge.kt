package com.nourcommunity.nour.widgets

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Flutter side of the Premium widgets (`HomeWidgetsLocalDatasource`): the pending tasbih taps, the
 * mosque logo and the ayah audio. The snapshot itself is written by the `home_widget` plugin.
 */
class WidgetsBridge private constructor(private val context: Context) : MethodChannel.MethodCallHandler {
  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    try {
      when (call.method) {
        "closeTaps" ->
            result.success(
                TapStore.close(context, call.argument<String>("session").orEmpty()).map {
                  mapOf("id" to it.id, "dhikrId" to it.dhikrId, "day" to it.day, "count" to it.count)
                }
            )
        "deleteTaps" -> {
          val ids = call.argument<List<String>>("ids").orEmpty().toSet()
          check(TapStore.update(context) { it.delete(ids) }) { "taps not saved" }
          result.success(null)
        }
        "clear" -> {
          AyahAudioService.stop(context)
          AyahTextChoice.clear(context)
          deleteLogos(except = null)
          check(TapStore.update(context) { TapContent() }) { "taps not saved" }
          result.success(null)
        }
        "saveLogo" -> {
          val name = checkNotNull(call.argument<String>("name"))
          require(File(name).name == name) { "invalid name" }
          widgetsFolder(context).mkdirs()
          // Never read half-written by a widget.
          val temporary = File(widgetsFolder(context), "$name.tmp")
          temporary.writeBytes(checkNotNull(call.argument<ByteArray>("bytes")))
          check(temporary.renameTo(File(widgetsFolder(context), name))) { "logo not saved" }
          deleteLogos(except = name)
          result.success(null)
        }
        "deleteLogo" -> {
          deleteLogos(except = null)
          result.success(null)
        }
        "stopAudio" -> {
          AyahAudioService.stop(context)
          result.success(null)
        }
        else -> result.notImplemented()
      }
    } catch (e: Exception) {
      result.error("widgets", e.message, null)
    }
  }

  private fun deleteLogos(except: String?) {
    widgetsFolder(context)
        .listFiles { file -> file.name.startsWith("mosque_logo_") && file.name != except }
        ?.forEach { it.delete() }
  }

  companion object {
    fun register(context: Context, messenger: BinaryMessenger) {
      val channel = MethodChannel(messenger, "com.nourcommunity.nour/widgets")
      channel.setMethodCallHandler(WidgetsBridge(context.applicationContext))
      AyahAudioService.onStart = { channel.invokeMethod("audioStarted", null) }
    }
  }
}
