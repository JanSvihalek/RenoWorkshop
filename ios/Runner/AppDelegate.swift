import AVFoundation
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
      case "prevedVideo":
        guard let cesty = call.arguments as? [String: String],
          let z = cesty["z"], let na = cesty["na"]
        else {
          result(false)
          return
        }
        AppDelegate.prevedVideo(z: z, na: na, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Video v HEVC převede do H.264 (720p) - Edge a Chrome na počítačích
  /// HEVC spolehlivě nepřehrají.
  private static func prevedVideo(z: String, na: String, result: @escaping FlutterResult) {
    let cil = URL(fileURLWithPath: na)
    // Zbytek přerušeného převodu - do existujícího souboru se zapsat nedá.
    try? FileManager.default.removeItem(at: cil)
    guard
      let prevod = AVAssetExportSession(
        asset: AVURLAsset(url: URL(fileURLWithPath: z)),
        presetName: AVAssetExportPreset1280x720
      )
    else {
      result(false)
      return
    }
    prevod.outputURL = cil
    prevod.outputFileType = .mp4
    prevod.exportAsynchronously {
      let hotovo = prevod.status == .completed
      DispatchQueue.main.async { result(hotovo) }
    }
  }
}
