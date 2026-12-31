import Flutter
import UIKit
import AVFoundation

public class SoundEffectPlugin: NSObject, FlutterPlugin {

  private var maxConcurrentSounds = 1
  private var audioMap = [String : [AVAudioPlayer]]()
  private var registrar: FlutterPluginRegistrar? = nil

  public static func register(with registrar: FlutterPluginRegistrar) {
    let taskQueue = registrar.messenger().makeBackgroundTaskQueue?()
    let channel = FlutterMethodChannel(
        name: "org.lichess/sound_effect",
        binaryMessenger: registrar.messenger(),
        codec: FlutterStandardMethodCodec.sharedInstance(),
        taskQueue: taskQueue)
    let instance = SoundEffectPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
    instance.registrar = registrar
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "init":
        let args = call.arguments as! [String: Any]
        maxConcurrentSounds = (args["maxStreams"] as? Int) ?? 1
        // Nour fork: the AVAudioSession is owned by the app (AppAudioSession
        // via audio_session). The upstream code forced `.ambient` and switched
        // the session off on every background transition, which stopped the
        // Quran player when the screen locked. Sound effects simply play in
        // whatever category is active.
        result(nil)
    case "load":
        let args = call.arguments as! [String: Any]
        guard let audioId = args["soundId"] as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT",
                                message: "Invalid soundId",
                                details: "Expect a 'soundId' String" ))
            return
        }

        guard let path = args["path"] as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT",
                                message: "Invalid path",
                                details: "Expect a 'path' String" ))
            return
        }

        var player: AVAudioPlayer
        let resourceKey = registrar?.lookupKey(forAsset: path)
        let fullPath = Bundle.main.path(forResource: resourceKey, ofType: nil)!
        let pathUrl = URL(fileURLWithPath: fullPath)

        do {
            for i in 0..<maxConcurrentSounds {
                player = try AVAudioPlayer(contentsOf: pathUrl)
                player.prepareToPlay()
                if audioMap[audioId] == nil {
                    audioMap[audioId] = [player]
                } else if audioMap[audioId]!.count <= i {
                    audioMap[audioId]!.append(player)
                } else {
                    break
                }
            }
        } catch {
            result(FlutterError(code: "LOAD_ERROR",
                                message: "Failed to load audio file",
                                details: nil ))
            return
        }

        result(nil)
    case "play":
        let args = call.arguments as! [String: Any]
        guard let audioId = args["soundId"] as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT",
                                message: "Invalid soundId",
                                details: "Expect a 'soundId' String" ))
            return
        }

        guard let players = audioMap[audioId] else {
            result(FlutterError(code: "PLAY_ERROR",
                                message: "Invalid soundId",
                                details: "No audio player found for soundId: \(audioId)" ))
            return
        }

        let volume = args["volume"] as? Double ?? 1.0

        for player in players {
            if !player.isPlaying {
                player.volume = Float(volume)
                player.play()
                break
            }
        }

        result(nil)
    case "release":
        audioMap.removeAll()
        result(nil)
    default:
        result(FlutterMethodNotImplemented)
    }
  }
}
