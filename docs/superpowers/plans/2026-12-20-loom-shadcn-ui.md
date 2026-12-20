# Loom shadcn_ui Restyle Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace Loom's Material widgets with shadcn_ui ones so the app matches the approved mockups, with no change in behaviour.

**Architecture:** `ShadApp.custom` sits at the root, with a `MaterialApp` built inside it through `appBuilder`. `Scaffold` is kept for layout, and `ShadAppBuilder` supplies the toaster. Only `lib/app.dart`, `lib/screens/`, `lib/widgets/` and `lib/utils/` change. Models, storage and providers are untouched.

**Tech Stack:** Flutter 3.41.6 / Dart 3.11.4, flutter_riverpod 3.3.2, shadcn_ui ^0.59.0 (which re-exports `LucideIcons` and `kDefaultFontFamilyMono`).

**Spec:** `docs/superpowers/specs/2026-12-20-loom-shadcn-ui-design.md` (the full copy is in its Screens table)

## Global Constraints

- `shadcn_ui: ^0.59.0`. Do not raise the Flutter or Dart floor.
- Theme: `ShadZincColorScheme.light()` / `.dark()` with `themeMode: ThemeMode.system`.
- Timer digits use `fontFamily: kDefaultFontFamilyMono` with tabular figures. All other text uses the theme defaults (Geist).
- Icon-only buttons are wrapped in `Semantics(button: true, label: ...)` with these labels: "New loom" (only when the header button is icon-only; otherwise its text serves), "Start", "Pause", "More".
- Icon buttons for Start/Pause are 44×44. The ⋯ button is 40×40.
- All user-visible copy is exactly as in the spec's Screens table.
- Remove the commented JetBrains Mono block from `pubspec.yaml` and every `'JetBrains Mono'` reference.

## Review Focus

1. A 40-character name on a running card (name + badge + ⋯) must ellipsize, not overflow. → Task 2 test `long names ellipsize on a narrow phone`.
2. A huge time (`1000:00:00`) next to the Start button on a 320-pt-wide screen must not overflow. → Task 2 test `long names ellipsize on a narrow phone` (same pump, second card).
3. The name dialog with the keyboard up must keep the input and buttons visible. Check visually in Task 4.
4. Dark mode: the running border and the muted paused time must stay distinguishable. Check visually in Task 4.
5. The delete confirmation must show the time as of opening, not a stale value. → Task 3 test `delete asks for confirmation and states the time`.

---

### Task 1: shadcn root, theme and header summary

**Files:**
- Modify: `pubspec.yaml`, `lib/app.dart`
- Create: `lib/utils/loom_summary.dart`
- Test: `test/utils/loom_summary_test.dart`, `test/widgets/app_theme_test.dart`

**Interfaces:**
- **Produces:**
  - `String loomSummary(List<Loom> looms)`
  - `LoomApp`, which provides `ShadTheme` and `ShadToaster` to all descendants.

- [ ] **Write the failing tests:**
  - `loomSummary`:
    - `[]` → `''`
    - one paused loom → `'1 loom'`
    - four paused looms → `'4 looms'`
    - two running and two paused → `'2 running · 4 looms'`
    - one running out of one → `'1 running · 1 loom'`
  - `app_theme_test`:
    - `follows a dark phone setting`: set `tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark`, pump `LoomApp` with fake overrides, then expect `ShadTheme.of(tester.element(find.byType(HomeScreen))).brightness == Brightness.dark`
    - the light equivalent
- [ ] Run `flutter test test/utils/loom_summary_test.dart test/widgets/app_theme_test.dart`. Expected: FAIL.
- [ ] Implement:
  - `loomSummary`
  - `LoomApp`:
    - `ShadApp.custom(theme: ShadThemeData(brightness: light, colorScheme: ShadZincColorScheme.light()), darkTheme: …dark, themeMode: ThemeMode.system, appBuilder: …)`
    - The `appBuilder` returns `MaterialApp(title: 'Loom', theme: Theme.of(context), localizationsDelegates: [GlobalShadLocalizations.delegate], builder: (c, child) => ShadAppBuilder(child: child!), home: HomeScreen())`.
  - Clean up `pubspec.yaml`.
- [ ] Run `flutter analyze && flutter test`. Expected: no issues; all tests pass, including the 62 existing ones.
- [ ] Commit: `feat: shadcn_ui root with Zinc light/dark theme`.

### Task 2: Home screen and loom card

**Files:**
- Modify: `lib/screens/home_screen.dart`, `lib/widgets/loom_card.dart`
- Test: `test/widgets/home_screen_test.dart` (rewrite its finders; same scenarios plus the new ones below)

**Interfaces:**
- **Consumes:** `loomSummary`, `LoomApp` (Task 1), and the existing providers.
- **Produces:**
  - `LoomCard({required Loom loom, required VoidCallback onMore})`. The card only renders; the ⋯ flow lives in Task 3.
  - `String storageNoticeTitle(StorageNotice)` and `String? storageNoticeDescription(StorageNotice)`, replacing `storageNoticeMessage`.

The test helper `pumpApp` keeps the clock, repository and ticker overrides. Finders change as follows:

- `find.bySemanticsLabel('Start' | 'Pause' | 'More')` replaces `find.byTooltip`.
- `find.widgetWithText(ShadButton, 'New loom').first` finds the header button.

- [ ] **Write the failing tests:**
  - `shows a spinner, then the empty state`: expects `'No looms yet'` and `'Create a loom for each task you want to time. They keep counting even when Loom is closed.'`
  - `header shows the running summary`: with two running and one paused loom, expects `'2 running · 3 looms'`
  - `play starts the loom and the time follows the ticker`: same assertions as before, plus `find.text('Running')` while running and `findsNothing` after pause
  - `long names ellipsize on a narrow phone`:
    - set `tester.view.physicalSize = Size(320, 640)` with `devicePixelRatio = 1`
    - store a running loom named `'a' * 40` and a paused loom with `accumulated = Duration(hours: 1000)`
    - pump, then expect `tester.takeException()` to be null and `find.text('1000:00:00')` to find one widget
  - `shows a toast when a save fails`: expects `'Couldn't save'` and `'Changes may be lost if the app closes.'`
  - `shows a toast when stored data was recovered`: expects `'Saved data couldn't be read'` and `'A backup was kept and Loom started fresh.'`
  - `load error offers Retry`: expects `'Couldn't load your looms'`, `'Something went wrong reading your saved looms.'` and a `'Retry'` button; tapping it leads to the empty state
- [ ] Run `flutter test test/widgets/home_screen_test.dart`. Expected: FAIL.
- [ ] Implement per the spec's Screens table. Details:
  - Toasts: `ShadToaster.of(context).show(ShadToast.destructive(...))` for a failed save, and `ShadToast(...)` for recovered data.
  - Running badge: `ShadBadge.secondary` containing a 7-px green dot (`Color(0xFF16A34A)`) and the text "Running".
  - Running card border: `ShadBorder.all(color: theme.colorScheme.ring, width: 2)`.
  - Paused time colour: `mutedForeground`.
- [ ] Run `flutter analyze && flutter test`. Expected: no issues; all tests pass.
- [ ] Commit: `feat: shadcn home screen and loom cards`.

### Task 3: Name dialog, ⋯ sheet and confirmations

**Files:**
- Modify: `lib/widgets/loom_name_dialog.dart`
- Create: `lib/widgets/loom_actions_sheet.dart`
- Modify: `lib/widgets/loom_card.dart` (remove the old popup code), `lib/screens/home_screen.dart` (wire `onMore`)
- Test: `test/widgets/home_screen_test.dart`

**Interfaces:**
- **Consumes:** `LoomCard.onMore` (Task 2), `formatElapsed`, `validateLoomName`, `clockProvider`, `loomsProvider`.
- **Produces:**
  - `Future<String?> showLoomNameDialog(BuildContext, {String? initialName})`. The signature is unchanged.
  - `Future<void> showLoomActions(BuildContext context, WidgetRef ref, Loom loom)`, which opens the bottom sheet and runs rename, reset or delete, each with its confirmation.

- [ ] **Write the failing tests:**
  - `adding a loom shows it paused at 0:00:00`:
    - the dialog shows `'Name the task you want to time.'` and `'Up to 40 characters.'`
    - after typing `'  Deep work '`, tapping `ShadButton` 'Create' saves `'Deep work'`
  - `the name dialog blocks invalid names`:
    - 'Create' is disabled while empty
    - after entering `'a' * 41`, it shows `'Name must be 40 characters or fewer'` and Create stays disabled
    - Cancel saves nothing
  - `the more sheet shows state and actions`: for a paused loom at 5 min, tapping More shows `'Paused at 0:05:00'`, `'Rename'`, `'Reset to 0:00:00'` and `'Delete'`
  - `reset asks for confirmation`:
    - shows `"Reset 'Deep work'?"` and `'The timer stops and goes back to 0:00:00.'`
    - Cancel keeps `0:05:00`
    - confirming sets `0:00:00`
  - `rename updates the card`: shows `'Rename loom'` and `"Pick a new name. The time on it doesn't change."`, then Save
  - `delete asks for confirmation and states the time`:
    - for a running loom started at t0, advance the clock 90 s, then open Delete
    - expect `"Delete 'Deep work'?"` and `"Its tracked time (0:01:30) will be lost. This can't be undone."`
    - confirm, then expect the empty state and the ticker disposed
- [ ] Run `flutter test test/widgets/home_screen_test.dart`. Expected: FAIL.
- [ ] Implement:
  - Use `showShadSheet(side: ShadSheetSide.bottom, ...)` with a `ShadSheet` whose rows are full-width 52-pt tappable rows.
  - Use `showShadDialog` with `ShadDialog.alert` for confirmations. Its actions go in a column: action first, Cancel below.
  - The name dialog uses `ShadDialog` with a `ShadInput`. The hint shows until the field has been edited; after that, any validation error replaces it.
- [ ] Run `flutter analyze && flutter test`. Expected: no issues; all tests pass.
- [ ] Commit: `feat: shadcn dialogs, actions sheet and confirmations`.

### Task 4: Visual check against the mockups

- [ ] Build for Linux and run under Xvfb at 393×852 in light and dark mode. Capture the home, empty, new loom (with keyboard focus), sheet, delete confirmation and toast screens.
- [ ] Compare them with the mockups. Fix any spacing or colour gaps that would be visible on the phone, re-running `flutter test` after each fix.
- [ ] Commit any fixes: `style: match shadcn mockups`.
