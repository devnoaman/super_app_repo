import Flutter
import UIKit

/// Pins mini apps as Home Screen quick actions and reports shortcut launches.
public class SuperAppManagerPlugin: NSObject, FlutterPlugin {
  static let channelName = "super_app_manager/shortcuts"
  static let activityType = "io.superapp.openMiniApp"

  static var pendingLaunchId: String?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: channelName,
      binaryMessenger: registrar.messenger()
    )
    let instance = SuperAppManagerPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.addApplicationDelegate(instance)
    VoipCallManager.shared.attach(messenger: registrar.messenger())
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "takePendingLaunch":
      let id = SuperAppManagerPlugin.pendingLaunchId
      SuperAppManagerPlugin.pendingLaunchId = nil
      result(id)
    case "pin":
      guard let args = call.arguments as? [String: Any],
            let id = args["id"] as? String, !id.isEmpty,
            let name = args["name"] as? String, !name.isEmpty else {
        result("failed")
        return
      }
      SuperAppManagerPlugin.pinQuickAction(id: id, name: name)
      result("pinned")
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  public func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [AnyHashable: Any] = [:]
  ) -> Bool {
    if let item = launchOptions[UIApplication.LaunchOptionsKey.shortcutItem]
      as? UIApplicationShortcutItem
    {
      SuperAppManagerPlugin.capture(item)
    }
    if let url = launchOptions[UIApplication.LaunchOptionsKey.url] as? URL {
      SuperAppManagerPlugin.capture(url: url)
    }
    VoipCallManager.shared.start()
    return true
  }

  public func application(
    _ application: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    SuperAppManagerPlugin.capture(url: url)
    return url.host == "s"
  }

  public func application(
    _ application: UIApplication,
    performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> Void
  ) {
    SuperAppManagerPlugin.capture(shortcutItem)
    guard let id = shortcutItem.userInfo?["miniAppId"] as? String,
          let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
          let url = URL(string: "superapp://s/\(encoded)") else {
      completionHandler(false)
      return
    }
    SuperAppManagerPlugin.capture(url: url)
    if let delegate = application.delegate as? FlutterAppDelegate {
      completionHandler(delegate.application(application, open: url, options: [:]))
      return
    }
    completionHandler(true)
  }

  public func application(
    _ application: UIApplication,
    continue userActivity: NSUserActivity,
    restorationHandler: @escaping ([Any]) -> Void
  ) -> Bool {
    SuperAppManagerPlugin.capture(userActivity)
    return userActivity.activityType == SuperAppManagerPlugin.activityType
  }

  static func capture(_ activity: NSUserActivity) {
    guard activity.activityType == activityType,
          let id = activity.userInfo?["miniAppId"] as? String,
          !id.isEmpty else { return }
    pendingLaunchId = id
  }

  static func capture(_ item: UIApplicationShortcutItem) {
    guard item.type == activityType,
          let id = item.userInfo?["miniAppId"] as? String,
          !id.isEmpty else { return }
    pendingLaunchId = id
  }

  static func capture(url: URL) {
    guard url.host == "s" else { return }
    let id = url.pathComponents.dropFirst().first
    guard let id, !id.isEmpty else { return }
    pendingLaunchId = id.removingPercentEncoding ?? id
  }

  static func pinQuickAction(id: String, name: String) {
    let items = (UIApplication.shared.shortcutItems ?? []).filter {
      ($0.userInfo?["miniAppId"] as? String) != id
    }
    let item = UIApplicationShortcutItem(
      type: activityType,
      localizedTitle: name,
      localizedSubtitle: nil,
      icon: UIApplicationShortcutIcon(systemImageName: "square.grid.2x2"),
      userInfo: ["miniAppId": id as NSString]
    )
    UIApplication.shared.shortcutItems = Array(([item] + items).prefix(4))
  }
}
