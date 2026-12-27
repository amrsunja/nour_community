import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // flutter_local_notifications: the app delegate forwards notification
    // taps (onDidReceiveNotificationResponse / launch details) to the plugins.
    // Without it firebase_messaging becomes the delegate and drops taps on
    // local reminders (docs/v2_premium/06 §2.2).
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    HeadingPlugin.register(
      with: engineBridge.pluginRegistry.registrar(forPlugin: "HeadingPlugin")!
    )
    WidgetsPlugin.register(
      with: engineBridge.pluginRegistry.registrar(forPlugin: "WidgetsPlugin")!
    )
  }
}
