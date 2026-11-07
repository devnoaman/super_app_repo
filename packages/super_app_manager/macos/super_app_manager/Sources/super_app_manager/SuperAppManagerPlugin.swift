import Cocoa
import FlutterMacOS

/// macOS has no Home Screen pin API; pin requests are unsupported.
public class SuperAppManagerPlugin: NSObject, FlutterPlugin {
  static let channelName = "super_app_manager/shortcuts"

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger
    )
    let instance = SuperAppManagerPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
    let calls = FlutterMethodChannel(
      name: "super_app_manager/calls",
      binaryMessenger: registrar.messenger
    )
    calls.setMethodCallHandler { call, result in
      switch call.method {
      case "start", "reportIncoming", "reportOutgoing", "endCall",
           "updateCall", "handlePush", "endAll":
        result(nil)
      case "voipToken", "takePending":
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "takePendingLaunch":
      result(nil)
    case "pin":
      result("unsupported")
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
