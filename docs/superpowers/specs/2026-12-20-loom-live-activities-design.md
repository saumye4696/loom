# Loom: Live Activities with a Pause button (design)

- **Date:** 2026-12-20
- **Status:** Draft, waiting for the owner's approval
- **Builds on:** `2026-11-03-loom-design.md` (§12 planned this hook), `2026-12-20-loom-shadcn-ui-design.md`

## Intent

Every running loom shows on the iPhone Lock Screen and in the Dynamic Island, counting up live. A **Pause** button there pauses that loom without unlocking the phone or opening Loom. When the owner next opens Loom, the paused loom shows the right time.

The owner is a Java developer learning Flutter by building Loom. This feature adds the first native iOS code, so the plan should explain the Swift and platform-channel parts as it goes.

## Goals

- Each running loom gets its own Live Activity, showing the loom's name and a time that counts up. Swift's timer text handles the counting, so Flutter sends no ticks.
- **Pause** on the Lock Screen or in the expanded Dynamic Island pauses that loom: its banked time grows by the length of the current run, and it stops running. The app doesn't open.
- Loom shows a pause made from the Lock Screen the next time it comes to the foreground. If the app was alive in the background at the time, it shows the pause straight away.
- Starting, pausing, resetting, renaming or deleting a loom in the app keeps its Live Activity in step.
- Tapping a Live Activity, anywhere but the button, opens Loom.

## Non-goals

- Start or Resume, Reset, or Delete from a Live Activity.
- Remote updates through Apple's push service (APNs).
- Live Activities on iOS 16.x. Interactive buttons need iOS 17, so iOS 16 users simply get none.
- Android, Apple Watch, and Home Screen widgets.
- Signing for a real iPhone. The bundle ID is still `com.example.loom`. That comes with the separate backlog item "Run-through on a real iPhone".

## Anti-goals (a failure even if it technically works)

- The Live Activity and the app disagree about a loom's time.
- A pause made from the Lock Screen gets lost because the app later saves its own out-of-date list over it.
- The Swift and Dart pause rules drift apart, or Swift damages saved data it doesn't understand.
- The app crashes or misbehaves on iOS < 17, on Android, or in widget tests.

## Constraints

- **Toolchain:** Flutter 3.41.6 / Dart 3.11.4 stay. **Xcode 15.4 and an iOS 17 simulator runtime are required.** The owner installs both; the Mac is on macOS 14.4.1, and Xcode 16 would also need a macOS update. The current Xcode 14.3.1 can't compile interactive Live Activities.
- **Order of work (builder's call):** step zero is the owner installing Xcode 15.4 and the iOS 17 simulator. Install it next to Xcode 14.3.1 as `Xcode-15.4.app` and switch to it with `sudo xcode-select -s`; the owner runs that `sudo` command. Dart tasks that don't depend on where the data is stored (the bridge interface, the sync provider, `reload()`) may go before the spike. The repository's storage options come after the spike.
- **iOS versions:** the deployment target stays at 13.0. All ActivityKit and App Intents code is wrapped in `@available(iOS 17.0, *)`.
- **No new Dart packages.** The bridge is a `MethodChannel`, which is part of Flutter.
- **Storage:** the format stays as it is. `loom.state` holds `{"version": 1, "looms": [...]}` with the fields from `Loom.toJson`. Swift reads and writes that same JSON.
- `flutter analyze` stays clean, and the existing 78 tests keep passing.

## Approaches

1. **Pause in Swift, with the same saved data (chosen).** The button runs a `LiveActivityIntent`. iOS runs that intent inside the app's process, launching the app in the background if it isn't running. So the intent can read `loom.state` from `UserDefaults.standard` (where `SharedPreferencesAsync` keeps it), pause the loom, and write it back. Flutter reloads when it comes back to the foreground. The cost: the pause rule exists in both Dart and Swift, and shared test fixtures keep the two in step. Chosen because the pause happens without unlocking, which is the reason for the button.
   - **Verify early:** the first task is a spike proving the intent reads and writes `UserDefaults.standard` in the app process on the iOS 17 simulator. **Fallback** if it doesn't: move storage into an App Group. That means `SharedPreferencesAsyncFoundationOptions(suiteName: 'group.com.example.loom')` plus a one-time copy of the existing `loom.state`. If the fallback is needed, the owner is told before building continues.
2. **The button opens Loom, and Flutter pauses.** No Swift copy of the pause logic, but the Lock Screen asks for Face ID and opens the app. Rejected: it defeats the point of the button.
3. **The intent starts a background Flutter engine to run the Dart pause.** No copied logic, but starting an engine within an intent's short time budget is fragile. Rejected.

**Bridge (owner agreed, builder's proposal):** a hand-written `MethodChannel` instead of the `live_activities` package. Version 2.5 and later of that package need Dart 3.12, the button logic is custom Swift anyway, and the owner learns more from writing it.

## Design

### What the owner sees

**Lock Screen / banner:**
```
┌──────────────────────────────────────────┐
│ Deep work                                │
│ 1:04:37                        [ ❚❚ ]    │
└──────────────────────────────────────────┘
```
- **Dynamic Island, compact:** a timer icon on the leading side, the live time on the trailing side.
- **Dynamic Island, minimal:** the timer icon.
- **Dynamic Island, expanded:** the name, the live time, and the Pause button.
- **Style:** the Zinc dark look, with the time in a monospaced font.

### Behaviour rules

| Event | Live Activity |
|---|---|
| A loom starts (in the app) | One starts for it. |
| A running loom is renamed | It updates to show the new name. |
| A running loom pauses, resets or is deleted (in the app) | It ends and disappears straight away. |
| Pause is tapped on the Lock Screen or in the Dynamic Island | The loom is paused in the saved data, then the Live Activity ends and disappears. |
| Loom comes to the foreground or launches | The app reloads its looms from storage, then syncs: each running loom ends up with exactly one Live Activity, and nothing else has one. This also restarts Live Activities that iOS ended after its ~8-hour limit. |
| Live Activities are turned off in iOS Settings, or iOS < 17 | Nothing happens, and no error is shown. |
| More looms are running than iOS allows Live Activities for one app (builder's call) | The most recently started looms get them. If iOS refuses a start, the rest are skipped without an error. When one ends, the next sync gives the next loom a slot. |

### Flutter side

- **`LiveActivityBridge`** (new, `lib/live_activity/`): an interface with one method, `sync(List<RunningLoom>)`, and a stream `externalChanges`. `RunningLoom` holds `id`, `name`, and `effectiveStart = startedAt − accumulated` (UTC). This follows the `LoomRepository` pattern: tests use a fake, and the default on anything but iOS does nothing.
- **`MethodChannelLiveActivityBridge`:** channel `loom/live_activities`.
  - Flutter → iOS: `sync`, whose argument is a list of `{id, name, effectiveStartMs}`.
  - iOS → Flutter: `loomsChangedExternally`, with no arguments.
- **`liveActivitySyncProvider`** (in `providers/`): watches `loomsProvider`. Whenever the list of running looms changes (id, name or effective start), it calls `sync`. It also listens to `externalChanges` and reloads the looms. `LoomApp` or `HomeScreen` keeps it alive.
- **`LoomsNotifier.reload()`** (new): waits for any queued saves to finish, reads from the repository again, and replaces the state. The current list stays on screen while it loads, with no spinner. It's called when the app resumes (`HomeScreen`'s existing `AppLifecycleListener.onResume`) and when `loomsChangedExternally` arrives.

### iOS side

**The owner creates the Xcode wiring by hand, guided (owner's decision).** The plan stops at a checkpoint where the owner, in Xcode 15.4, does the following:

1. Opens `ios/Runner.xcworkspace`.
2. Uses File › New › Target › Widget Extension to create `LoomWidgets`, with "Include Live Activity" ticked and "Include Configuration App Intent" unticked. When Xcode asks to activate the new scheme, chooses Cancel.
3. Sets the extension's deployment target to iOS 17.0.
4. Gives `PauseLoomIntent.swift` and `LoomActivityAttributes.swift` membership in both `Runner` and `LoomWidgets`.
5. Adds the shared fixtures folder to `RunnerTests` as a folder reference.

Each step says why it's needed. The builder then confirms the result by building (`flutter build ios --simulator`) and by checking the target list. The builder writes the Swift code; the owner does the Xcode GUI work. Nobody hand-edits `project.pbxproj`.

- **Widget extension target** `LoomWidgets` (SwiftUI), containing the `ActivityConfiguration` for the views above.
- **`LoomActivityAttributes`:** the fixed part is `loomId`; the changing part is `name` and `effectiveStart: Date`. The name sits in the changing part so a rename can update it.
- **`PauseLoomIntent: LiveActivityIntent`**, with a `loomId` parameter. Its source file is compiled into both targets: the widget needs the type for `Button(intent:)`, and the app runs it. Its `perform()`:
  1. Read `loom.state` from `UserDefaults.standard`. If it's missing, can't be read, or isn't version 1, end the activity and stop without writing.
  2. Find the loom by `id`. If it's running: `accumulatedMs += max(0, now − startedAt)` in whole milliseconds, then `startedAt = null`.
  3. Write the JSON back, keeping every other field and every other loom exactly as it was. Decode into a dictionary, not a fixed struct, so fields Swift doesn't know about survive.
  4. End that loom's activity with `.immediate` dismissal.
  5. If the Flutter engine is running, send `loomsChangedExternally`.
- **`LiveActivityController`** (app target, `@available(iOS 17)`): handles `sync`. It starts, updates or ends `Activity<LoomActivityAttributes>` instances so that the set matches the list. It checks `ActivityAuthorizationInfo().areActivitiesEnabled` first.
- **`Info.plist`:** `NSSupportsLiveActivities = YES`.

### Keeping Swift and Dart in step

- **Shared fixtures** in `test/fixtures/live_activity/` (for example `pause_running.before.json`, `pause_running.after.json`, and a fixed "now"):
  - a Dart test checks that `Loom.pause` turns before into after;
  - an XCTest in `RunnerTests` checks that the Swift pause does the same.
- **More Swift tests:** pausing a loom that's already paused changes nothing; unknown fields survive; unreadable data is left untouched.

## Testing

- **Dart unit and widget tests:**
  - the sync provider calls the fake bridge with the right running list on start, pause, rename, reset and delete;
  - `reload()` picks up an external change and doesn't flash the spinner;
  - resuming triggers a reload;
  - an `externalChanges` event triggers a reload.
- **Swift XCTests:** the shared fixtures above.
- **Manual check on the iOS 17 simulator:**
  - start two looms → two Live Activities, counting;
  - lock, tap Pause on one → it disappears;
  - unlock and open Loom → that loom shows as paused at the right time.

## Settled during the builder check

- **Milliseconds:** Swift truncates to whole milliseconds, matching Dart's `inMilliseconds`.
- **Background launches:** when iOS launches the app in the background just to run the intent, the Flutter side must not sync a stale list. It syncs only after loading, and the intent has already written the pause by then.
- **Short times:** iOS's timer text shows short times as `4:07`, while the app shows `0:04:07`. This is accepted.

## Left to the builder

- Exact SwiftUI spacing and colours, and the Swift file layout.
- How the channel encodes its arguments.
- Where the sync provider is kept alive.
- How the XCTest target reads the shared fixture files.
