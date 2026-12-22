# Loom Live Activities with Pause: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Each running loom shows as an iOS 17 Live Activity that counts up, with a Pause button. The button pauses the loom in saved data without opening the app.

**Architecture:**
- Flutter tells iOS which looms are running through one idempotent `sync` call on a `MethodChannel`.
- Swift starts, updates and ends Live Activities to match that list.
- The Pause button is a `LiveActivityIntent`, which iOS runs in the app process. It pauses the loom directly in `loom.state` (`UserDefaults.standard`), ends the Live Activity, and tells Flutter, which reloads.
- Shared JSON fixtures keep the Swift and Dart pause rules identical.

**Tech Stack:** Flutter 3.41.6 / Dart 3.11.4, Riverpod 3 (hand-written), Swift 5.9, ActivityKit, App Intents, WidgetKit, XCTest, Xcode 15.4.

**Spec:** `docs/superpowers/specs/2026-12-20-loom-live-activities-design.md`

## Global Constraints

- Flutter 3.41.6 / Dart 3.11.4. **No new Dart packages.**
- Xcode 15.4 with an iOS 17 simulator runtime. The owner installs these (Task 0).
- The deployment target stays 13.0. All ActivityKit and App Intents code is wrapped in `@available(iOS 17.0, *)`.
- The storage format is unchanged: key `loom.state` holds `{"version": 1, "looms": [...]}` with the `Loom.toJson` fields `id`, `name`, `createdAt`, `accumulatedMs`, `startedAt`.
- Channel name `loom/live_activities`.
  - Flutter → iOS: method `sync`, with a list of `{id, name, effectiveStartMs}`.
  - iOS → Flutter: method `loomsChangedExternally`, with no arguments.
- **The owner does every Xcode GUI step.** Nobody hand-edits `project.pbxproj`.
- `flutter analyze` reports no issues, and all tests pass (78 existing, plus the new ones).
- Commit on `loom-v1` only. Never commit to `main`, and never push unless the owner asks.
- The owner is learning Flutter and iOS. Each task's report explains the Swift and platform concepts it introduces, in a few lines.

## Review Focus

1. **Fractional seconds in saved dates.** `DateTime.now().toUtc().toIso8601String()` writes **six** fractional digits on iOS (`…T09:00:00.123456Z`), but `Loom.toJson` can also write three or none. Swift must parse all three forms and must not rewrite dates for looms it didn't pause. Covered by Task 6 fixtures `pause_running_micro` and `other_loom_untouched`.
2. **The phone's clock is earlier than `startedAt`** (clock changed, or time-zone or NTP skew). The pause banks zero, not a negative time. Covered by the fixture `clock_behind_start`.
3. **A save the app queued before a Lock Screen pause.** `reload()` must wait for that save to finish, so the save can't overwrite the pause after the reload. Covered by the Task 2 test `reload waits for queued saves`.
4. **Cold background launch.** Flutter may load the old list before the intent writes, and sync it. iOS can't start activities in the background, so the only harm is a brief stale state; `loomsChangedExternally` then corrects it. Covered by the Task 3 test `external change reloads and re-syncs`.
5. **More running looms than iOS allows.** The most recently started come first, and failures are skipped. Covered by the Task 1 test `runningLooms orders most recently started first` and Task 7's controller rule.

---

### Task 0 (owner): Install Xcode 15.4 and the iOS 17 simulator

Do this before Task 5. Tasks 1–4 don't need it.

- [ ] **Step 1 (owner):** Download Xcode 15.4 from developer.apple.com/download/all (this needs your Apple ID). Unzip it, rename it to `Xcode-15.4.app`, and move it into `/Applications`. Keep `Xcode.app` (14.3.1).
- [ ] **Step 2 (owner):** Run `sudo xcode-select -s /Applications/Xcode-15.4.app/Contents/Developer`, then open Xcode 15.4 once to accept the license and install components. In Xcode › Settings › Platforms, add **iOS 17.5**.
- [ ] **Step 3 (builder verifies):**
  - `xcodebuild -version` → `Xcode 15.4`
  - `xcrun simctl list runtimes | grep "iOS 17"` → one line
  - `flutter doctor` → the Xcode section has no ✗
  - **Why:** interactive Live Activity buttons (`Button(intent:)`) arrived in iOS 17, and only Xcode 15+ has the iOS 17 SDK.

---

### Task 1: Live Activity bridge interface and running list

**Files:**
- Create: `lib/live_activity/live_activity_bridge.dart`
- Test: `test/live_activity/running_looms_test.dart`
- Modify: `test/helpers/fakes.dart` (add `FakeLiveActivityBridge`)

**Interfaces (Produces):**
- `class RunningLoom { final String id; final String name; final DateTime effectiveStart; }`
  - value equality and `hashCode`
  - `Map<String, Object> toChannel()` → `{'id', 'name', 'effectiveStartMs': effectiveStart.millisecondsSinceEpoch}`
- `List<RunningLoom> runningLooms(List<Loom> looms)`: running looms only, `effectiveStart = startedAt! − accumulated`, sorted by `startedAt` descending.
- `abstract interface class LiveActivityBridge { Future<void> sync(List<RunningLoom> running); Stream<void> get externalChanges; }`
- `class NoopLiveActivityBridge implements LiveActivityBridge`: `sync` does nothing, `externalChanges` is `Stream.empty()`.
- In `fakes.dart`, `FakeLiveActivityBridge` has:
  - `List<List<RunningLoom>> syncs`
  - `void emitExternalChange()`
  - a broadcast `StreamController<void>`

- [ ] **Step 1: Write failing tests**, using `t0 = DateTime.utc(2026, 12, 20, 9)`:
  - `runningLooms skips paused looms`: two looms, one paused → the result has a length of 1.
  - `runningLooms computes effectiveStart`: `startedAt: t0`, `accumulated: 5 min` → `effectiveStart == t0 − 5 min`.
  - `runningLooms orders most recently started first`: started at `t0` and at `t0 + 1 min` → the result's ids are `['b', 'a']`.
  - `toChannel encodes milliseconds`: `effectiveStartMs == (t0 − 5 min).millisecondsSinceEpoch`.
- [ ] **Step 2:** Run `flutter test test/live_activity/running_looms_test.dart` → FAIL (the import isn't found).
- [ ] **Step 3:** Implement the interfaces above.
- [ ] **Step 4:** Run `flutter analyze && flutter test` → no issues, all pass.
- [ ] **Step 5:** Commit: `feat: Live Activity bridge interface and running list`.

---

### Task 2: `LoomsNotifier.reload()`

**Files:**
- Modify: `lib/providers/looms_notifier.dart`
- Test: `test/providers/looms_notifier_test.dart`

**Interfaces:**
- Consumes: the existing `LoomsNotifier`, `_saveQueue`, `loomRepositoryProvider`.
- Produces: `Future<void> reload()`. It awaits `_saveQueue`, then `load()`s from the repository and sets `state = AsyncData(result.looms)`. It never passes through `AsyncLoading`. If the load fails, it keeps the current state and shows nothing. It's a no-op before the first load completes.

- [ ] **Step 1: Write failing tests** in the existing file:
  - `reload picks up a change made outside the app`: after load, set `repo.saved = [paused copy]`, call `reload()` → `looms(container)` equals the paused copy.
  - `reload never shows loading`: listen to `loomsProvider` and record each state; after `reload()`, no recorded state `isLoading`.
  - `reload waits for queued saves`: call `start('a')` without awaiting it. Then, outside the app, set `repo.saved` to a version where `a` is paused, and call `reload()`. Assert the order: the save runs first, then the load. Use a repository whose save completes on a `Completer`, so you can check the load hasn't happened before the save completes.
  - `reload keeps state when load fails`: `repo.failNextLoadWith = Exception()` → the state is unchanged and `storageNoticeProvider` is null.
- [ ] **Step 2:** Run `flutter test test/providers/looms_notifier_test.dart` → the 4 new tests FAIL.
- [ ] **Step 3:** Implement `reload()`.
- [ ] **Step 4:** Run `flutter analyze && flutter test` → no issues, all pass.
- [ ] **Step 5:** Commit: `feat: reload looms from storage without a loading flash`.

---

### Task 3: Sync provider, plus reload on resume

**Files:**
- Create: `lib/providers/live_activity_sync.dart`
- Modify: `lib/screens/home_screen.dart`
- Test: `test/providers/live_activity_sync_test.dart`, `test/widgets/home_screen_test.dart`

**Interfaces:**
- Consumes: `runningLooms`, `LiveActivityBridge`, `NoopLiveActivityBridge` (Task 1); `reload()` (Task 2).
- Produces:
  - `final liveActivityBridgeProvider = Provider<LiveActivityBridge>(...)`. It returns `MethodChannelLiveActivityBridge()` only when `!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS` (that class comes in Task 4; until then, return the noop in every case). Otherwise it returns `NoopLiveActivityBridge()`.
  - `final liveActivitySyncProvider = Provider<void>(...)`:
    - `ref.listen(loomsProvider, fireImmediately: true)` → on `AsyncData` only, compute `runningLooms`, and call `bridge.sync`. Do this every time, with no de-duplication. `loomsProvider` only changes on user actions and reloads, never on ticks. Re-syncing after a reload is what restarts a Live Activity that iOS ended after its ~8-hour limit;
    - subscribe to `bridge.externalChanges` → `ref.read(loomsProvider.notifier).reload()`;
    - cancel the subscription in `ref.onDispose`.
  - `HomeScreen.build` calls `ref.watch(liveActivitySyncProvider)`. Its `onResume` also calls `ref.read(loomsProvider.notifier).reload()`, keeping the existing ticker invalidation.

- [ ] **Step 1: Write failing provider tests**, using `ProviderContainer.test` with the `FakeLiveActivityBridge`, `FakeClock` and `InMemoryLoomRepository`:
  - `syncs once after load`: one stored running loom → `syncs.length == 1`, with that loom.
  - `does not sync while loading`: before load completes → `syncs` is empty.
  - `start, pause, rename, reset and delete each re-sync`: after each action, the last sync matches the expected list (empty after pause, reset and delete; the new name after rename).
  - `reload re-syncs even when nothing changed`: call `reload()` with storage unchanged → `syncs.length` grows by 1, with the same list.
  - `external change reloads and re-syncs`: the repo is changed outside the app so that the running loom is paused, then `emitExternalChange()` → the loom shows as paused and the last sync is `[]`.
- [ ] **Step 2: Write a failing widget test** in `home_screen_test.dart`: `resuming reloads looms`. Change the repo outside the app, then call `tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed)` (after `paused`), then `pumpAndSettle` → the card shows the new state.
- [ ] **Step 3:** Run both test files → the new tests FAIL.
- [ ] **Step 4:** Implement the providers and the `HomeScreen` changes.
- [ ] **Step 5:** Run `flutter analyze && flutter test` → no issues, all pass.
- [ ] **Step 6:** Commit: `feat: keep Live Activities in sync with running looms`.

---

### Task 4: MethodChannel bridge (Dart side)

**Files:**
- Create: `lib/live_activity/method_channel_bridge.dart`
- Modify: `lib/providers/live_activity_sync.dart` (pick this bridge on iOS)
- Test: `test/live_activity/method_channel_bridge_test.dart`

**Interfaces:**
- Produces: `class MethodChannelLiveActivityBridge implements LiveActivityBridge` with a `MethodChannelLiveActivityBridge({MethodChannel channel = const MethodChannel('loom/live_activities')})` constructor.
  - `sync` invokes `'sync'` with `[for (r in running) r.toChannel()]`, and swallows `PlatformException` and `MissingPluginException`. A Live Activity failure must never break the app.
  - The constructor sets a method call handler. `'loomsChangedExternally'` adds to a broadcast controller exposed as `externalChanges`.

- [ ] **Step 1: Write failing tests** with `TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler`:
  - `sync sends id, name and effectiveStartMs`: check the recorded `MethodCall` and its arguments.
  - `sync ignores PlatformException`: the handler throws → `await bridge.sync(...)` completes normally.
  - `sync ignores a missing plugin`: no handler is set → completes normally.
  - `loomsChangedExternally emits on externalChanges`: send the call with `handlePlatformMessage`, using `StandardMethodCodec().encodeMethodCall(MethodCall('loomsChangedExternally'))` → the stream emits once.
- [ ] **Step 2:** Run the test → FAIL.
- [ ] **Step 3:** Implement the bridge, and switch `liveActivityBridgeProvider` to use it on iOS.
- [ ] **Step 4:** Run `flutter analyze && flutter test` → no issues, all pass. Then `flutter run` on the iOS 16.4 simulator: the app works as before. Native code doesn't exist yet, so `MissingPluginException` is swallowed.
- [ ] **Step 5:** Commit: `feat: method channel bridge for Live Activities`.

---

### Task 5 (guided owner checkpoint): Create the widget extension target

**Files (builder creates first):**
- `ios/Shared/LoomActivityAttributes.swift`
- `ios/Shared/LoomStore.swift`
- `ios/Shared/PauseLoomIntent.swift`
- `test/fixtures/live_activity/pause_cases.json` (`[]` for now)

Each Swift file holds only `import Foundation` and a one-line comment, so the targets build before the real code arrives.

- [ ] **Step 1 (builder):** Create the stub files above. Commit: `chore: stub shared Swift files for Live Activities`.
- [ ] **Step 2 (owner, builder guides live):** In Xcode 15.4, open `ios/Runner.xcworkspace`. The builder gives one instruction at a time and says why for each:
  1. Use **File › New › Target… › Widget Extension**:
     - product name `LoomWidgets`;
     - **Include Live Activity: on**, **Include Configuration App Intent: off**;
     - Finish, then **Cancel** the "Activate scheme" prompt, so `flutter run` keeps using Runner.
     - *Why:* a Live Activity's UI runs in its own extension bundle, not in the app.
  2. Select the **LoomWidgets** target, then General › Minimum Deployments → **17.0**.
     - *Why:* `Button(intent:)` needs iOS 17.
  3. Drag the `ios/Shared` folder into the project navigator. Choose "Create groups", and tick targets **Runner** and **LoomWidgets**.
     - *Why:* the widget needs the attribute and intent types to draw the button, and the app runs the intent.
  4. Select `LoomStore.swift` and `PauseLoomIntent.swift`. In the File inspector, confirm that both Runner and LoomWidgets are ticked.
  5. Drag `test/fixtures/live_activity` into the project as a **folder reference** (the blue folder), with target **RunnerTests** only.
     - *Why:* the Swift tests read the same JSON fixtures as the Dart tests.
  6. Select the **Runner** target, then the Info tab: add `NSSupportsLiveActivities` (Boolean) = `YES`.
  7. Delete the generated `LoomWidgets/LoomWidgets.swift` (the Home Screen widget, which is out of scope) and `LoomWidgetsLiveActivity.swift`. Choose "Move to Trash". Keep `LoomWidgetsBundle.swift`, `Assets.xcassets` and `Info.plist`.
- [ ] **Step 3 (builder verifies):**
  - `xcodebuild -list -workspace ios/Runner.xcworkspace` lists the targets `Runner`, `RunnerTests` and `LoomWidgets`.
  - `grep -c "ios/Shared\|Shared/" ios/Runner.xcodeproj/project.pbxproj` is at least 1.
  - Empty `LoomWidgetsBundle.swift`'s body for now, so it compiles.
  - `flutter build ios --simulator --debug` succeeds.
  - Explain to the owner what changed in `project.pbxproj`, at the level of targets and build phases.
- [ ] **Step 4:** Commit the Xcode changes, the `ios/LoomWidgets/` folder and `ios/Runner/Info.plist`: `chore: add LoomWidgets Live Activity extension target`.

---

### Task 6: Swift pause rule with shared fixtures

**Files:**
- Modify: `ios/Shared/LoomStore.swift`, `test/fixtures/live_activity/pause_cases.json`, `ios/RunnerTests/RunnerTests.swift`
- Test (Dart): `test/live_activity/pause_fixtures_test.dart`

**Interfaces (Produces, Swift):**
- `enum LoomStore`:
  - `static let stateKey = "loom.state"`
  - `static func paused(stateJSON: String, loomId: String, now: Date) -> String?` is pure. It returns new JSON, or `nil` when it should write nothing: unreadable data, version ≠ 1, or an unknown id.
  - `static func pause(loomId: String, now: Date, defaults: UserDefaults = .standard) -> Bool` reads the key, calls `paused`, and writes the result. It returns whether it wrote.
- **Rule:**
  - Work on `[String: Any]` from `JSONSerialization`.
  - For the target loom only, when `startedAt` isn't null: `accumulatedMs += max(0, floor((now − startedAt) × 1000))`, then `startedAt = NSNull()`.
  - Already paused → return the input unchanged (not `nil`).
  - Never touch other keys or other looms.
  - Parse dates with `ISO8601DateFormatter` using `.withInternetDateTime` and `.withFractionalSeconds`, falling back to the form without fractions. Handle six digits by trimming the fraction to three before parsing.
- **Fixture format:** an array of `{ "name", "now", "loomId", "before", "after", "dart": bool }`. `before` and `after` are full `loom.state` objects. `after: null` means "write nothing". `dart: false` marks cases Dart can't model, such as unknown fields.

- [ ] **Step 1: Write the fixtures**, using `now = "2026-12-20T10:00:00.000Z"`:
  - `pause_running`: `startedAt 09:00:00.000Z`, `accumulatedMs 300000` → `3900000`, `startedAt null`.
  - `pause_running_micro`: `startedAt "2026-12-20T09:59:58.123456Z"`, `acc 0` → `1876`.
  - `already_paused`: unchanged.
  - `clock_behind_start`: `startedAt 10:05:00.000Z` → `acc` unchanged, `startedAt null`.
  - `other_loom_untouched`: two looms, both running; pause `a` → `b` is byte-identical in its fields, including its 6-digit `startedAt` string.
  - `unknown_fields_kept` (`dart: false`): an extra top-level `"future": 1` and a per-loom `"colour": "red"` both survive.
  - `unknown_loom` → `after: null`.
  - `wrong_version` (`version: 2`) → `after: null`.
- [ ] **Step 2: Write the failing Dart test** `pause_fixtures_test.dart`. For each case with `dart: true` and a non-null `after`: decode `before` with `Loom.fromJson`, apply `.pause(now)` to `loomId`, re-encode, and expect it to equal `after`'s looms (compare as parsed maps, with dates compared as `DateTime`). Run it → it should **pass** at once, since Dart already has the rule. If it fails, the fixture is wrong; fix the fixture, never `Loom`.
- [ ] **Step 3: Write failing XCTests** in `RunnerTests.swift`:
  - `testPauseFixtures` loads `pause_cases.json` from `Bundle(for: Self.self)`, runs `LoomStore.paused` on each case, and compares with `JSONSerialization` objects (`NSDictionary.isEqual`).
  - `testPauseWritesToDefaults` uses `UserDefaults(suiteName: "loom.tests")!`: pausing a running loom returns `true` and the stored value changes.
  - `testPauseLeavesUnreadableDataAlone`: the stored value is `"not json"` → returns `false`, and the stored value is still `"not json"`.
- [ ] **Step 4:** Run `xcodebuild test -workspace ios/Runner.xcworkspace -scheme Runner -destination 'platform=iOS Simulator,name=iPhone 15,OS=17.5'` → FAIL. Run `flutter build ios --simulator --debug` first if xcconfig files are missing.
- [ ] **Step 5:** Implement `LoomStore`.
- [ ] **Step 6:** Run the XCTests and `flutter test` again → all pass.
- [ ] **Step 7:** Commit: `feat: Swift pause rule matching Dart, with shared fixtures`.

---

### Task 7: Live Activity views, Pause intent and controller

**Files:**
- Modify: `ios/Shared/LoomActivityAttributes.swift`, `ios/Shared/PauseLoomIntent.swift`, `ios/LoomWidgets/LoomWidgetsBundle.swift`, `ios/Runner/AppDelegate.swift`
- Create: `ios/LoomWidgets/LoomLiveActivity.swift`, `ios/Runner/LiveActivityPlugin.swift`

**Interfaces (Produces, Swift):**
- `struct LoomActivityAttributes: ActivityAttributes`:
  - `let loomId: String`
  - `struct ContentState: Codable, Hashable { var name: String; var effectiveStart: Date }`
- `struct PauseLoomIntent: LiveActivityIntent`:
  - `@Parameter var loomId: String`, plus `init()` and `init(loomId:)`;
  - `perform()` calls `LoomStore.pause(loomId:now: Date())`, then ends every `Activity<LoomActivityAttributes>` whose `attributes.loomId == loomId` with `.immediate` dismissal, then posts `NotificationCenter.default` `Notification.Name("LoomsChangedExternally")`. It returns `.result()`.
- `LoomLiveActivity: Widget` uses `ActivityConfiguration(for: LoomActivityAttributes.self)`:
  - **Lock Screen:** the name; `Text(timerInterval: state.effectiveStart...Date.distantFuture, countsDown: false)` in a monospaced font; `Button(intent: PauseLoomIntent(loomId:))` with a `pause.fill` icon and the accessibility label "Pause".
  - **Dynamic Island:** compact leading is the `timer` icon; compact trailing is the timer text, with a fixed width; minimal is the `timer` icon; expanded holds the name, timer and button.
  - **Colours:** Zinc dark: background `#09090B`, foreground `#FAFAFA`, muted `#A1A1AA`.
- `LoomWidgetsBundle` lists only `LoomLiveActivity()`.
- `final class LiveActivityPlugin: NSObject` (Runner only):
  - `static func register(with registrar: FlutterPluginRegistrar)` creates the channel `loom/live_activities`.
  - It handles `sync`: on iOS 17+, and only if `ActivityAuthorizationInfo().areActivitiesEnabled`, it reconciles.
    - Running ids not present → `Activity.request(attributes:content:pushType: nil)`, in list order, stopping at the first thrown error (the limit).
    - Present with a different state → `update`.
    - Present but not in the list → `end(.immediate)`.
    - Below iOS 17 or when disabled, it returns `nil`.
  - It observes `LoomsChangedExternally` and invokes `loomsChangedExternally` on the channel, on the main thread.
- In `AppDelegate.didInitializeImplicitFlutterEngine`, add `LiveActivityPlugin.register(with: engineBridge.pluginRegistry.registrar(forPlugin: "LiveActivityPlugin")!)`.

- [ ] **Step 1:** Implement all of the above. Run `flutter build ios --simulator --debug` → it succeeds.
- [ ] **Step 2: Storage check (the spike the spec asked for).** On the iPhone 15 / iOS 17.5 simulator: `flutter run`, start a loom, press ⌘L to lock, tap Pause on the Live Activity. Then run `plutil -p "$(xcrun simctl get_app_container booted com.example.loom data)/Library/Preferences/com.example.loom.plist"` → the `loom.state` entry has `startedAt` null for that loom. (`simctl spawn booted defaults read` reads the simulator-wide store, not the app's sandbox, so it won't show the app's data.)
  - **If the value didn't change, STOP.** Report to the owner: the intent isn't writing the app's standard storage, so the App Group fallback in the spec is needed. Don't build the fallback without the owner's go-ahead.
- [ ] **Step 3:** Run `flutter analyze && flutter test` and the XCTests → all pass.
- [ ] **Step 4:** Commit: `feat: Live Activity with a Pause button for running looms`.

---

### Task 8: End-to-end check and handoff

- [ ] **Step 1 (manual, iOS 17.5 simulator, take screenshots):**
  1. Start two looms → two Live Activities count up. The Dynamic Island shows the most recent one.
  2. Rename one in the app → its Live Activity updates.
  3. Lock, tap Pause on one → it disappears.
  4. Unlock and open Loom → that loom shows as paused, with its time matching the pause moment (±1 s).
  5. Pause the other one in the app → its Live Activity ends.
  6. Kill the app with a loom running, tap Pause on the Lock Screen, then open Loom → it shows as paused.
  7. Tap a Live Activity's body (not the button) → Loom opens.
  8. Turn off Live Activities in Settings › Loom, then start a loom → no Live Activity and no error.
  9. Run once on the iOS 16.4 simulator (switch Xcode if needed): the app works, with no Live Activities.
- [ ] **Step 2:** Update `loom-context.md`:
  - Architecture: add `live_activity/` and `ios/Shared`, `ios/LoomWidgets`.
  - Toolchain: Xcode 15.4, and `xcode-select`.
  - Backlog: remove "iOS Live Activity / Dynamic Island".
  - Check: the new test count plus the XCTest command.
- [ ] **Step 3:** Commit: `docs: record Live Activities in the context handoff`.
