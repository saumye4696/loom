import Foundation
import ActivityKit

// Data for one running loom's Live Activity. `loomId` is fixed for the life of
// the activity; `ContentState` is what Flutter can change via `update`.
@available(iOS 17.0, *)
struct LoomActivityAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    var name: String
    var effectiveStart: Date
  }

  let loomId: String
}
