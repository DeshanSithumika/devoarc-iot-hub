import Flutter
import NetworkExtension
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DevoArcNetwork") else { return }
    // BodyCam module: join the camera Wi-Fi (NEHotspotConfiguration). OrbitDrive needs no iOS
    // channels (notification/media access does not exist on iOS; the Dart side returns defaults).
    let channel = FlutterMethodChannel(name: "devoarc/network", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "joinWifi":
        guard let args = call.arguments as? [String: Any],
              let ssid = args["ssid"] as? String, !ssid.isEmpty,
              let password = args["password"] as? String else {
          result(false)
          return
        }
        // Shows the system "Join Wi-Fi network?" prompt. Needs the Hotspot Configuration
        // capability (Runner.entitlements).
        let config = NEHotspotConfiguration(ssid: ssid, passphrase: password, isWEP: false)
        config.joinOnce = false
        NEHotspotConfigurationManager.shared.apply(config) { error in
          DispatchQueue.main.async {
            if let error = error as NSError? {
              result(error.domain == NEHotspotConfigurationErrorDomain
                && error.code == NEHotspotConfigurationError.alreadyAssociated.rawValue)
            } else {
              result(true)
            }
          }
        }
      case "route":
        result(true)  // iOS routes local-network traffic over Wi-Fi by itself
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
