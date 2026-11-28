import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let stateDefaults = UserDefaults.standard
  private let vault = SecureVault()
  private let backupBridge = BackupBridge()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    BackupFiles.shared.registerBackgroundTask()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let backupChannel = FlutterMethodChannel(name: "pochenette/backup", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    backupChannel.setMethodCallHandler { [backupBridge] call, result in backupBridge.handle(call, result: result) }
    let channel = FlutterMethodChannel(
      name: "pochenette/local",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "GONE", message: "AppDelegate released", details: nil))
        return
      }
      switch call.method {
      case "appInfo":
        result(["version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "", "build": Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""])
      case "load":
        result(self.stateDefaults.string(forKey: "state"))
      case "save":
        guard let payload = call.arguments as? String else {
          result(FlutterError(code: "SAVE", message: "Invalid payload", details: nil))
          return
        }
        self.stateDefaults.set(payload, forKey: "state")
        result(nil)
      case "secureGet":
        guard let key = call.arguments as? String else { result(FlutterError(code: "SECURE", message: "Missing key", details: nil)); return }
        do { result(try self.vault.read(key)) } catch { result(FlutterError(code: "SECURE", message: "Secure storage unavailable", details: nil)) }
      case "secureSet":
        guard let args = call.arguments as? [String: Any], let key = args["key"] as? String else { result(FlutterError(code: "SECURE", message: "Missing key", details: nil)); return }
        do { try self.vault.write(key, args["value"] as? String); result(nil) } catch { result(FlutterError(code: "SECURE", message: "Secure storage unavailable", details: nil)) }
      case "dialUssd":
        guard let code = call.arguments as? String else {
          result(FlutterError(code: "DIAL", message: "Missing code", details: nil))
          return
        }
        let encoded = code.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? code
        guard let url = URL(string: "tel:\(encoded)") else {
          result(FlutterError(code: "DIAL", message: "Cannot open dialer", details: nil))
          return
        }
        UIApplication.shared.open(url, options: [:]) { success in
          if success {
            result(nil)
          } else {
            result(FlutterError(code: "DIAL", message: "Cannot open dialer", details: nil))
          }
        }
      case "permission":
        // SMS inbox access is Android-only.
        result(false)
      case "requestPermission":
        result(false)
      case "readInbox":
        result(
          FlutterError(
            code: "UNSUPPORTED",
            message: "SMS sync is not available on iOS",
            details: nil
          )
        )
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
