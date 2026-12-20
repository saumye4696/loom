# Loom — v1 Design

- **Date:** 2026-11-03
- **Status:** Draft — awaiting review
- **Platform:** Flutter (Dart), iPhone as primary target

## 1. Problem

The iOS Clock app offers a single stopwatch. To track time on a different task you must reset it, losing the first task's time. Loom gives each task its own named stopwatch ("loom"), so you can track several tasks side by side.

## 2. Goals and success criteria

1. Create any number of named looms.
2. Each loom is a count-up stopwatch: start, pause, resume, reset.
3. Looms run independently; any number may run at the same time.
4. Elapsed time stays correct while the phone is locked, the app is backgrounded, or iOS kills the app.
5. All looms and their state survive app restarts.
6. The code is idiomatic Riverpod with clear layer boundaries, so each piece can be understood and tested on its own.

## 3. Non-goals for v1

Each of these is deliberately excluded. Section 12 notes how the design leaves room for the first two.

- "One at a time" (exclusive) mode setting
- Lock Screen / Dynamic Island (Live Activity)
- Session history or per-day/week reports (Loom keeps one running total per loom)
- Notifications or alarms
- Reordering, colours or icons per loom
- Accounts, sync, or any backend

## 4. Key decisions

| Decision | Choice | Why |
|---|---|---|
| Timer type | Count up | Time tracking per task |
| Concurrency | Independent | Requested; exclusive mode later |
| Timing method | Store `accumulated` + `startedAt` timestamps; compute elapsed on demand | Correct across backgrounding and kills with no background execution |
| State management | Riverpod 3.x, providers written by hand (no codegen) | Chosen by user; hand-written to keep every provider visible while learning |
| Storage | `shared_preferences` (`SharedPreferencesAsync`), one JSON value | Small data set; already a dependency |
| Storage boundary | `LoomRepository` interface | Storage can change without touching UI or state |
| Time base | Wall-clock UTC | Only clock that survives an app kill; negative spans clamped to zero |
| IDs | UUID v4 (`uuid` package) | Collision-safe if sync or Live Activity is added later |

## 5. Architecture

Four layers. Each layer depends only on the layers below it.

```
ui/         screens and widgets — render state, forward user intents
providers/  Riverpod — state, actions, ticker, clock
data/       LoomRepository — load / save
models/     Loom — pure Dart, no Flutter or Riverpod imports
```

### File layout

```
lib/
  main.dart                              ProviderScope + runApp(LoomApp())
  app.dart                               LoomApp: MaterialApp, theme
  models/loom.dart                       Loom
  data/loom_repository.dart              abstract LoomRepository, LoadResult
  data/shared_prefs_loom_repository.dart SharedPrefsLoomRepository
  providers/clock.dart                   clockProvider
  providers/looms_notifier.dart          loomsProvider, LoomsNotifier
  providers/storage_notice.dart          storageNoticeProvider
  providers/ticker.dart                  tickerProvider
  screens/home_screen.dart               HomeScreen
  widgets/loom_card.dart                 LoomCard
  widgets/loom_name_dialog.dart          LoomNameDialog (create + rename)
  utils/duration_format.dart             formatElapsed(Duration)
test/
  models/loom_test.dart
  data/shared_prefs_loom_repository_test.dart
  providers/looms_notifier_test.dart
  utils/duration_format_test.dart
  widgets/home_screen_test.dart
  helpers/fakes.dart                     FakeClock, InMemoryLoomRepository
```

## 6. Domain model — `Loom`

Immutable. Every operation returns a new instance. No method reads the system clock; callers pass `now` in.

```dart
class Loom {
  final String id;            // UUID v4
  final String name;          // trimmed, 1–40 characters
  final DateTime createdAt;   // UTC
  final Duration accumulated; // time banked from completed runs, >= 0
  final DateTime? startedAt;  // UTC start of the current run; null when paused

  bool get isRunning => startedAt != null;

  Duration elapsedAt(DateTime now);
  Loom start(DateTime now);
  Loom pause(DateTime now);
  Loom reset();
  Loom rename(String name);

  Map<String, dynamic> toJson();
  factory Loom.fromJson(Map<String, dynamic> json);
}
```

### Behaviour of each operation

| Operation | When paused | When running |
|---|---|---|
| `elapsedAt(now)` | `accumulated` | `accumulated + max(0, now − startedAt)` |
| `start(now)` | sets `startedAt = now` | no change |
| `pause(now)` | no change | `accumulated += max(0, now − startedAt)`; `startedAt = null` |
| `reset()` | `accumulated = 0` | `accumulated = 0`, `startedAt = null` (ends paused at 0:00:00) |
| `rename(name)` | new name | new name, keeps running |

The name rule is: trim the name, then it must be 1–40 characters. It is enforced in one function, `validateLoomName(String) → String?`, which returns an error message or null. `models/loom.dart` exports it, and both the dialog and the notifier use it. The notifier throws `ArgumentError` for an invalid name.

## 7. Persistence

### Interface

```dart
class LoadResult {
  final List<Loom> looms;
  final bool recoveredFromUnreadableData; // true if stored data was backed up and discarded
}

abstract class LoomRepository {
  Future<LoadResult> load();
  Future<void> save(List<Loom> looms);
}
```

### Stored format

There is one key, `loom.state`, holding a JSON string:

```json
{
  "version": 1,
  "looms": [
    {
      "id": "3f1c…",
      "name": "Deep work",
      "createdAt": "2026-11-03T04:30:00.000Z",
      "accumulatedMs": 5400000,
      "startedAt": "2026-11-03T05:32:00.000Z"
    }
  ]
}
```

- Timestamps are ISO-8601 UTC. `accumulatedMs` is an integer number of milliseconds. `startedAt` is `null` when the loom is paused.
- The list is stored in display order, oldest `createdAt` first. New looms are appended to the end.
- `save` always writes the full list. A successful save therefore repairs any earlier failed one.

### Loading rules

- **Key missing:** returns an empty list with `recoveredFromUnreadableData = false`.
- **Valid version-1 data:** returns the looms.
- **Unreadable data** (bad JSON, a missing or wrong-typed field, a missing `version`, or a `version` other than 1): copies the raw string to `loom.state.backup` (overwriting any earlier backup), removes `loom.state`, and returns an empty list with `recoveredFromUnreadableData = true`. Stored data is never discarded without first being backed up.

## 8. State management

### Providers

```dart
// Injectable time source. Tests override it with a FakeClock.
final clockProvider =
    Provider<DateTime Function()>((ref) => () => DateTime.now().toUtc());

// Storage. Tests override it with InMemoryLoomRepository.
final loomRepositoryProvider = Provider<LoomRepository>(
    (ref) => SharedPrefsLoomRepository(SharedPreferencesAsync()));

// The list of looms plus every action on it.
final loomsProvider =
    AsyncNotifierProvider<LoomsNotifier, List<Loom>>(LoomsNotifier.new);

// One-off storage messages for the UI (null = nothing to show).
final storageNoticeProvider =
    NotifierProvider<StorageNoticeNotifier, StorageNotice?>(StorageNoticeNotifier.new);

// Repaint signal: emits clock() immediately, then every second.
final tickerProvider = StreamProvider.autoDispose<DateTime>(...);
```

`StorageNotice` is an enum with two values: `recoveredFromUnreadableData` and `saveFailed`. `StorageNoticeNotifier` has `show(StorageNotice)` and `clear()`.

### `LoomsNotifier`

- **`build()`** awaits `repository.load()`. If `recoveredFromUnreadableData` is true, it calls `storageNotice.show(recoveredFromUnreadableData)`. It returns the looms.
- **Actions:** `add(String name)`, `start(String id)`, `pause(String id)`, `reset(String id)`, `rename(String id, String name)`, `delete(String id)`. Each returns `Future<void>`.
- **Each action follows the same four steps:**
  1. `now = clock()`
  2. Build the new list by applying the matching `Loom` operation.
  3. `state = AsyncData(newList)`, so the UI updates immediately.
  4. Add a save of the new list to the save queue, and return the future that completes when that save finishes. The UI does not await it; tests do.
- **Save queue:** a private `Future<void>` chain, so saves run strictly in order and a slower earlier save can never overwrite a later one. A failed save is caught, reported with `storageNotice.show(saveFailed)`, and does not break the chain.
- **Unknown id:** the action does nothing and does not save.
- **Called before the first load completes:** the action throws `StateError` (via `state.requireValue`). The UI only shows controls once data has loaded.

### Ticker

- `LoomCard` watches `tickerProvider` only when its loom is running. A paused card shows `loom.accumulated` and never rebuilds on ticks.
- When no loom is running, nothing watches the ticker, and `autoDispose` cancels its stream. With nothing running, the app does no periodic work.
- `HomeScreen` registers an `AppLifecycleListener` whose `onResume` calls `ref.invalidate(tickerProvider)`. The display then refreshes immediately on return instead of up to one second later.

### Data flow — tapping Start

```
LoomCard ─▶ ref.read(loomsProvider.notifier).start(id)
          ─▶ now = clock(); newList = list with loom.start(now)
          ─▶ state = AsyncData(newList)   ─▶ card rebuilds as running
          ─▶ queue repository.save(newList)
card watches tickerProvider ─▶ each tick: text = formatElapsed(loom.elapsedAt(tick))
```

### Data flow — app launch

```
ProviderScope ─▶ HomeScreen watches loomsProvider
              ─▶ AsyncLoading (spinner) ─▶ build() loads ─▶ AsyncData(list)
              ─▶ running looms show the correct elapsed time immediately (from startedAt)
```

## 9. UI

### HomeScreen

- Keeps the existing app bar style: title "Loom", JetBrains Mono, letter-spacing 4, blue, and a "+" action.
- Uses `loomsProvider.when(...)`:
  - **loading:** a centred progress indicator
  - **error:** the message "Couldn't load your looms" with a Retry button that calls `ref.invalidate(loomsProvider)`
  - **data, empty:** "No looms yet. Tap + to start one."
  - **data, not empty:** a `ListView` of `LoomCard`s in stored order
- **"+":** opens `LoomNameDialog` in create mode. If the result is non-null, calls `add(name)`.
- `ref.listen(storageNoticeProvider)` shows a `SnackBar` for each notice, then calls `clear()`:
  - `recoveredFromUnreadableData`: "Saved data couldn't be read. A backup was kept and Loom started fresh."
  - `saveFailed`: "Couldn't save — changes may be lost if the app closes."

### LoomNameDialog

- One text field and Cancel / Save buttons. The field is pre-filled in rename mode.
- Save is disabled while `validateLoomName` returns an error, and the error text is shown under the field.
- Returns the trimmed name, or `null` if cancelled.

### LoomCard

- Shows the loom name, the elapsed time from `formatElapsed`, and a play/pause icon button that calls `start` or `pause`.
- A running card uses the theme's primary colour for the time and its border. A paused card uses the default colours.
- A trailing `PopupMenuButton` (⋯) offers:
  - **Rename:** opens `LoomNameDialog` in rename mode.
  - **Reset:** asks "Reset '<name>' to 0:00:00?" with Cancel / Reset.
  - **Delete:** asks "Delete '<name>'? Its tracked time will be lost." with Cancel / Delete.
- The time is drawn in JetBrains Mono with `FontFeature.tabularFigures()`, so the digits don't shift as they change.

### `formatElapsed(Duration)`

Always returns `H:MM:SS`. Hours have no upper limit; minutes and seconds are zero-padded; sub-second time is truncated. Examples: `0:00:00`, `0:04:07`, `1:05:09`, `125:00:01`.

### Font

Add JetBrains Mono Regular and Bold `.ttf` files (SIL Open Font License) from the official JetBrains Mono release to `fonts/`. Declare them in `pubspec.yaml` under the family name `JetBrains Mono`.

## 10. Error handling summary

| Situation | Behaviour |
|---|---|
| Stored data unreadable | Back up to `loom.state.backup`, start empty, SnackBar once |
| Repository `load()` throws | `loomsProvider` enters error state; error view with Retry |
| Save fails | In-memory state kept; SnackBar; next successful save writes the full list |
| Device clock moved backwards | Negative spans clamped to zero in `elapsedAt` and `pause` |
| Invalid name | Dialog blocks Save; notifier throws `ArgumentError` as a backstop |
| Action on unknown id | No change, no save |

## 11. Testing strategy

Tests are written before the code they cover (TDD).

- **`loom_test.dart` (pure Dart):**
  - every row of the behaviour table in §6, using fixed `DateTime`s
  - pause banks the run; start twice equals start once
  - clamping when `now` is before `startedAt`
  - JSON round trip, with `startedAt` both null and non-null
  - `validateLoomName` edge cases: empty, whitespace only, 40 and 41 characters, surrounding whitespace trimmed
- **`duration_format_test.dart`:** the examples in §9, plus sub-second truncation.
- **`shared_prefs_loom_repository_test.dart`:** uses `InMemorySharedPreferencesAsync` from `shared_preferences_platform_interface`.
  - missing key returns an empty list
  - save then load round trip
  - unreadable data (bad JSON, `version: 2`, missing field) is backed up, the key is cleared, and the flag is set
- **`looms_notifier_test.dart`:** uses `ProviderContainer` with `FakeClock` and `InMemoryLoomRepository` overrides.
  - each action updates state and persists
  - saves complete in order
  - a failing save shows `saveFailed`, and the next save still runs
  - unknown id is a no-op
  - reload after the fake clock moves forward 1 hour shows the running loom's elapsed time increased by 1 hour
- **`home_screen_test.dart` (widget tests):**
  - loading, then the empty state
  - add a loom through the dialog
  - play, then pause
  - the displayed time advances when the clock and ticker are overridden
  - reset asks for confirmation; rename updates the card
  - the SnackBar appears for each notice

## 12. Extension points (designed for, not built)

- **Exclusive mode:** `LoomsNotifier.start` is the only place a loom starts. A future `settingsProvider` with `exclusive: bool` makes `start` pause the other running looms in the same state update.
- **Live Activity / Dynamic Island:** a future provider uses `ref.listen(loomsProvider)` and sends each running loom's `name` and `effectiveStart = startedAt − accumulated` to a native iOS widget extension. SwiftUI's timer text counts up from that date by itself, so `models/`, `data/`, and the UI need no changes.

## 13. Changes to the existing scaffold

- Replace `lib/models/loom_model.dart` (`LoomModel {elapsed, isRunning}`) with `lib/models/loom.dart` (`Loom`).
- Rename `lib/screens/Home.dart` to `home_screen.dart` and `lib/widgets/Stopwatch_card.dart` to `loom_card.dart`, following the `file_names` lint.
- Remove the commented-out counter code, the `MyApp.sharedPrefs()` constructor, and the debug `print` calls from `main.dart` and `Home.dart`.
- Delete `example_list.json`; §7 replaces it.
- Replace the default `test/widget_test.dart` with the tests in §11.
- **Git hygiene:**
  - `build/` and `.dart_tool/` are listed in `.gitignore` but are already tracked. Untrack them with `git rm -r --cached build .dart_tool`.
  - `.idea/` is not ignored. Add it to `.gitignore` and untrack it too.

## 14. Dependencies

- **Add:** `flutter_riverpod` (3.x) and `uuid` (4.x).
- **Keep:** `shared_preferences` (already `^2.5.6`).
- **Dev, add:** `shared_preferences_platform_interface`, for the in-memory test backend.

Exact version constraints are set to the latest stable releases when the implementation plan is written.
