import Flutter
import UIKit
import XCTest

@testable import Runner

class RunnerTests: XCTestCase {

  private func parse(_ s: String) -> NSDictionary? {
    guard let data = s.data(using: .utf8),
      let obj = try? JSONSerialization.jsonObject(with: data) as? NSDictionary
    else { return nil }
    return obj
  }

  private func json(_ obj: Any) -> String {
    let data = try! JSONSerialization.data(withJSONObject: obj)
    return String(data: data, encoding: .utf8)!
  }

  func testPauseFixtures() throws {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(
        forResource: "pause_cases", withExtension: "json", subdirectory: "live_activity"))
    let cases = try XCTUnwrap(
      JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [[String: Any]])
    XCTAssertFalse(cases.isEmpty)

    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

    for c in cases {
      let name = c["name"] as! String
      let now = try XCTUnwrap(formatter.date(from: c["now"] as! String), name)
      let result = LoomStore.paused(
        stateJSON: json(c["before"]!), loomId: c["loomId"] as! String, now: now)
      if c["after"] is NSNull {
        XCTAssertNil(result, name)
      } else {
        let out = try XCTUnwrap(result.flatMap(parse), name)
        XCTAssertEqual(out, c["after"] as? NSDictionary, name)
      }
    }
  }

  func testPauseWritesToDefaults() {
    let defaults = UserDefaults(suiteName: "loom.tests")!
    defaults.removePersistentDomain(forName: "loom.tests")
    let before =
      #"{"version":1,"looms":[{"id":"a","name":"A","createdAt":"2026-12-20T08:00:00.000Z","accumulatedMs":0,"startedAt":"2026-12-20T09:00:00.000Z"}]}"#
    defaults.set(before, forKey: LoomStore.stateKey)

    let now = Date(timeIntervalSince1970: 1_797_760_800)  // 2026-12-20T10:00:00Z
    XCTAssertTrue(LoomStore.pause(loomId: "a", now: now, defaults: defaults))

    let after = defaults.string(forKey: LoomStore.stateKey)
    XCTAssertNotEqual(after, before)
    let loom = (parse(after!)?["looms"] as? [[String: Any]])?.first
    XCTAssertEqual(loom?["accumulatedMs"] as? Int, 3_600_000)
    XCTAssertTrue(loom?["startedAt"] is NSNull)
    defaults.removePersistentDomain(forName: "loom.tests")
  }

  func testPauseLeavesUnreadableDataAlone() {
    let defaults = UserDefaults(suiteName: "loom.tests")!
    defaults.removePersistentDomain(forName: "loom.tests")
    defaults.set("not json", forKey: LoomStore.stateKey)

    XCTAssertFalse(LoomStore.pause(loomId: "a", now: Date(), defaults: defaults))
    XCTAssertEqual(defaults.string(forKey: LoomStore.stateKey), "not json")
    defaults.removePersistentDomain(forName: "loom.tests")
  }

}
