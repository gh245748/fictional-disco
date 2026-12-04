import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Lets flutter_local_notifications present banners while the app is open.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Lets Dart open this app's page in the system settings.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MeskSettings") {
      FlutterMethodChannel(name: "mesk/settings", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { call, result in
          guard call.method == "openNotificationSettings" else {
            result(FlutterMethodNotImplemented)
            return
          }
          if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
          }
          result(nil)
        }
    }
  }
}
