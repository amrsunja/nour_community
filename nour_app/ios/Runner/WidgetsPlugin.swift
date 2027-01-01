import Flutter
import WidgetKit

/// Flutter side of the Premium widgets (`HomeWidgetsLocalDatasource`): the
/// pending tasbih taps, the mosque logo and the ayah audio. The snapshot itself
/// is written by the `home_widget` plugin.
final class WidgetsPlugin: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.nourcommunity.nour/widgets", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(WidgetsPlugin(), channel: channel)
    Task { @MainActor in
      AyahAudio.shared.onStart = { channel.invokeMethod("audioStarted", arguments: nil) }
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    do {
      switch call.method {
      case "closeTaps":
        let batches = try store().close(session: arguments["session"] as? String ?? "")
        result(batches.map { ["id": $0.id, "dhikrId": $0.dhikrId, "day": $0.day, "count": $0.count] })
      case "deleteTaps":
        try store().delete(ids: Set(arguments["ids"] as? [String] ?? []))
        result(nil)
      case "clear":
        Task { @MainActor in AyahAudio.shared.stop() }
        AyahTextChoice.showsTransliteration = false
        try deleteLogos(except: nil)
        try store().clear()
        result(nil)
      case "saveLogo":
        guard let name = arguments["name"] as? String, name == (name as NSString).lastPathComponent,
          let bytes = arguments["bytes"] as? FlutterStandardTypedData
        else { return result(FlutterError(code: "invalid_logo", message: nil, details: nil)) }
        let folder = try store().folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try bytes.data.write(to: folder.appendingPathComponent(name), options: .atomic)
        try deleteLogos(except: name)
        result(nil)
      case "deleteLogo":
        try deleteLogos(except: nil)
        result(nil)
      case "stopAudio":
        // The app's player owns the audio session from now on.
        Task { @MainActor in
          AyahAudio.shared.stop(restoreSession: false)
          result(nil)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    } catch {
      result(FlutterError(code: "widgets", message: "\(error)", details: nil))
    }
  }

  private func store() throws -> TapStore {
    guard let store = TapStore.shared else { throw CocoaError(.fileNoSuchFile) }
    return store
  }

  private func deleteLogos(except name: String?) throws {
    let folder = try store().folder
    let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    for file in files where file.hasPrefix("mosque_logo_") && file != name {
      try? FileManager.default.removeItem(at: folder.appendingPathComponent(file))
    }
  }
}
