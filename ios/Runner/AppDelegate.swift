import Flutter
import UIKit
import ActivityKit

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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LiveActivityPlugin") {
      LiveActivityPlugin.register(with: registrar)
    }
  }
}

// MARK: - LiveActivityPlugin

/// Bridges Flutter's `loom/live_activities` channel to ActivityKit.
final class LiveActivityPlugin: NSObject, FlutterPlugin {
  private let channel: FlutterMethodChannel
  private var lastReconcile: Task<Void, Never>?

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
    NotificationCenter.default.addObserver(
      self, selector: #selector(loomsChanged),
      name: Notification.Name("LoomsChangedExternally"), object: nil)
  }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "loom/live_activities", binaryMessenger: registrar.messenger())
    let instance = LiveActivityPlugin(channel: channel)
    // Registering as the delegate keeps `instance` alive.
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  @objc private func loomsChanged() {
    DispatchQueue.main.async {
      self.channel.invokeMethod("loomsChangedExternally", arguments: nil)
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "sync" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard #available(iOS 17.0, *) else {
      result(nil)
      return
    }
    guard let raw = call.arguments as? [[String: Any]] else {
      result(FlutterError(code: "bad_args", message: "sync expects a list of maps", details: nil))
      return
    }
    var wanted: [(id: String, state: LoomActivityAttributes.ContentState)] = []
    for item in raw {
      guard let id = item["id"] as? String,
        let name = item["name"] as? String,
        let ms = (item["effectiveStartMs"] as? NSNumber)?.int64Value
      else {
        result(FlutterError(code: "bad_args", message: "bad loom entry", details: nil))
        return
      }
      wanted.append(
        (id, .init(name: name, effectiveStart: Date(timeIntervalSince1970: Double(ms) / 1000))))
    }
    let items = wanted
    // Chain onto the previous reconcile so only one runs at a time and the
    // latest call is applied last. `handle` runs on the main thread, so
    // `lastReconcile` is only touched there.
    let previous = lastReconcile
    lastReconcile = Task {
      await previous?.value
      await LiveActivityPlugin.reconcile(items)
      await MainActor.run { result(nil) }
    }
  }

  @available(iOS 17.0, *)
  private static func reconcile(
    _ wanted: [(id: String, state: LoomActivityAttributes.ContentState)]
  ) async {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
    let wantedIds = Set(wanted.map { $0.id })
    var existing: [Activity<LoomActivityAttributes>] = []
    var seen = Set<String>()
    // Ended and dismissed activities are gone as far as we're concerned (iOS
    // ends them after 8 hours), so only active or stale ones count.
    let live = Activity<LoomActivityAttributes>.activities.filter {
      $0.activityState == .active || $0.activityState == .stale
    }
    for activity in live {
      // Keep one activity per loom; end any duplicates.
      if seen.insert(activity.attributes.loomId).inserted {
        existing.append(activity)
      } else {
        await activity.end(nil, dismissalPolicy: .immediate)
      }
    }

    // End activities for looms that are no longer running.
    for activity in existing where !wantedIds.contains(activity.attributes.loomId) {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
    // Update changed ones.
    for item in wanted {
      if let activity = existing.first(where: { $0.attributes.loomId == item.id }),
        activity.content.state != item.state
      {
        await activity.update(ActivityContent(state: item.state, staleDate: nil))
      }
    }
    // Start missing ones, most recent first; stop at the first failure (limit).
    for item in wanted where !existing.contains(where: { $0.attributes.loomId == item.id }) {
      do {
        _ = try Activity.request(
          attributes: LoomActivityAttributes(loomId: item.id),
          content: ActivityContent(state: item.state, staleDate: nil),
          pushType: nil)
      } catch {
        break
      }
    }
  }
}
