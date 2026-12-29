import Flutter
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

    // Složka s nenahranými fotkami nepatří do zálohy telefonu na iCloud
    // (lib/src/features/fotodokumentace/data/uloziste_fotek.dart).
    let soubory = FlutterMethodChannel(
      name: "renoworkshop/soubory",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    soubory.setMethodCallHandler { call, result in
      guard call.method == "nezalohovat", let cesta = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      var slozka = URL(fileURLWithPath: cesta, isDirectory: true)
      var hodnoty = URLResourceValues()
      hodnoty.isExcludedFromBackup = true
      do {
        try slozka.setResourceValues(hodnoty)
        result(nil)
      } catch {
        result(FlutterError(code: "zaloha", message: error.localizedDescription, details: nil))
      }
    }

    // Protějšek je v lib/src/core/platform/kanal_zarizeni.dart.
    let zarizeni = FlutterMethodChannel(
      name: "renoworkshop/zarizeni",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    zarizeni.setMethodCallHandler { call, result in
      switch call.method {
      case "nezhasinej":
        UIApplication.shared.isIdleTimerDisabled = (call.arguments as? Bool) ?? false
        result(nil)
      case "otevriNastaveni":
        if let adresa = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(adresa)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
