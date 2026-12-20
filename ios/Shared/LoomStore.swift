import Foundation

// LoomStore: the Swift copy of Dart's `Loom.pause`, working on the saved
// `loom.state` JSON. Foundation only, so it compiles into both the app and
// the widget extension (iOS 13+).
enum LoomStore {
  static let stateKey = "loom.state"

  /// Returns `stateJSON` with loom `loomId` paused as of `now`.
  ///
  /// Returns `nil` when nothing should be written: unreadable data, a version
  /// other than 1, an unknown id, or an unreadable `startedAt`. A loom that is
  /// already paused returns `stateJSON` unchanged. Other looms and unknown
  /// keys are never touched.
  static func paused(stateJSON: String, loomId: String, now: Date) -> String? {
    guard let data = stateJSON.data(using: .utf8),
      var state = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
      (state["version"] as? NSNumber)?.intValue == 1,
      var looms = state["looms"] as? [[String: Any]],
      let index = looms.firstIndex(where: { $0["id"] as? String == loomId })
    else { return nil }

    var loom = looms[index]
    if loom["startedAt"] == nil || loom["startedAt"] is NSNull { return stateJSON }

    guard let startedAt = loom["startedAt"] as? String,
      let startMicros = epochMicros(iso8601: startedAt),
      let accumulated = (loom["accumulatedMs"] as? NSNumber)?.int64Value
    else { return nil }

    let nowMicros = Int64((now.timeIntervalSince1970 * 1_000_000).rounded())
    let elapsedMs = max(0, floorDiv(nowMicros - startMicros, 1000))
    loom["accumulatedMs"] = accumulated + elapsedMs
    loom["startedAt"] = NSNull()
    looms[index] = loom
    state["looms"] = looms

    guard let out = try? JSONSerialization.data(withJSONObject: state),
      let text = String(data: out, encoding: .utf8)
    else { return nil }
    return text
  }

  /// Pauses the loom in `defaults` (the `loom.state` key). Returns whether it
  /// wrote anything.
  static func pause(loomId: String, now: Date, defaults: UserDefaults = .standard) -> Bool {
    guard let current = defaults.string(forKey: stateKey),
      let updated = paused(stateJSON: current, loomId: loomId, now: now),
      updated != current
    else { return false }
    defaults.set(updated, forKey: stateKey)
    return true
  }

  // MARK: - Dates

  // Dart writes 0, 3 or 6 fractional digits. ISO8601DateFormatter handles at
  // most 3, so split the fraction off, parse the whole seconds, and add the
  // fraction back as exact integer microseconds.
  private static func epochMicros(iso8601 text: String) -> Int64? {
    var whole = text
    var fractionMicros: Int64 = 0
    if let dot = text.firstIndex(of: "."), let z = text.lastIndex(of: "Z"), dot < z {
      let digits = String(text[text.index(after: dot)..<z])
      guard !digits.isEmpty, digits.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { return nil }
      let padded = (digits + "000000").prefix(6)
      fractionMicros = Int64(padded) ?? 0
      whole = String(text[..<dot]) + "Z"
    }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    guard let date = formatter.date(from: whole) else { return nil }
    return Int64(date.timeIntervalSince1970.rounded()) * 1_000_000 + fractionMicros
  }

  private static func floorDiv(_ a: Int64, _ b: Int64) -> Int64 {
    let q = a / b
    return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q
  }
}
