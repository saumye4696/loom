import Foundation
import ActivityKit
import AppIntents

// The Pause button on the Live Activity. As a LiveActivityIntent, iOS runs
// `perform()` in the app's process, so it writes the app's own UserDefaults.
@available(iOS 17.0, *)
struct PauseLoomIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Pause loom"

  @Parameter(title: "Loom ID")
  var loomId: String

  init() {}

  init(loomId: String) {
    self.loomId = loomId
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    _ = LoomStore.pause(loomId: loomId, now: Date())
    for activity in Activity<LoomActivityAttributes>.activities
    where activity.attributes.loomId == loomId {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
    NotificationCenter.default.post(name: Notification.Name("LoomsChangedExternally"), object: nil)
    return .result()
  }
}
