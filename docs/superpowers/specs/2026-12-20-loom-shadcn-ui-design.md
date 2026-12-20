# Loom — shadcn_ui restyle (design)

- **Date:** 2026-12-20
- **Status:** Approved by user ("let's build this", 2026-12-20, after reviewing the mockups)
- **Mockups:** `loom_shadcn_core_screens.png` and `loom_shadcn_choices.png`, sent in the Cowork chat on 2026-11-15
- **Builds on:** `docs/superpowers/specs/2026-11-03-loom-design.md`

## Intent

Move Loom off the stock Material look to shadcn_ui's clean, neutral style. Features stay exactly as they are in v1. Only the UI layer changes; the model, storage and Riverpod layers are untouched.

## Decisions

- **Palette:** Zinc, shadcn's default. These were recommendations in the mockups, and the user said "let's build this" without picking otherwise.
- **Dark mode:** light and dark Zinc, following the phone's setting (`ThemeMode.system`).
- **⋯ menu:** a bottom sheet with large rows, not a popover.
- **Fonts:** Geist for text and Geist Mono for timer digits, both bundled by shadcn_ui. The never-added JetBrains Mono is dropped.
- **Icons:** Lucide, which shadcn_ui uses.
- **Small additions accepted with the mockups:**
  - header line "N running · M looms"
  - paused times shown in the muted colour
  - "Up to 40 characters." hint under the name field
  - the delete confirmation states the time that will be lost

## Approaches considered

1. **`ShadApp` at the root, keeping Material's `Scaffold` underneath for layout (chosen).** Verified in a spike: all 62 tests still pass with shadcn_ui 0.59.0 on Flutter 3.41.6. Every visible widget becomes a shadcn one, while plumbing such as `Scaffold` and `SafeArea` stays.
2. **Pure shadcn with no Material at all.** We'd have to replace `Scaffold`, `SafeArea` handling and scroll behaviour ourselves for no visible gain.
3. **Keep Material and restyle it with a custom theme.** That's still Material underneath; the user chose a component library.

## Screens (match the mockups)

| Screen | Content |
|---|---|
| **Header** | Title "Loom", the muted count line below it, and a "New loom" button (sm, primary, + icon). The button is disabled until the looms load. |
| **Loom card** (`ShadCard`) | Top row: name, a "Running" badge with a green dot (running only), and a ghost ⋯ button. Bottom row: the time in Geist Mono (muted when paused), then Start (filled, ▶) or Pause (outline, ❚❚). Icon buttons are 44×44 for touch. A running card has a ring-coloured border. |
| **Empty state** | Timer icon tile, "No looms yet", "Create a loom for each task you want to time. They keep counting even when Loom is closed.", and a "New loom" button. |
| **Load error** | Cloud-off icon tile, "Couldn't load your looms", "Something went wrong reading your saved looms.", and a "Retry" button (outline). |
| **New / rename dialog** (`ShadDialog`) | Title "New loom" or "Rename loom". Description "Name the task you want to time." or "Pick a new name. The time on it doesn't change." Label "Name", input with placeholder "e.g. Deep work", hint "Up to 40 characters." The validation error replaces the hint once the user has typed. Buttons: Cancel (outline) and Create / Save (primary, disabled while invalid). |
| **⋯ sheet** (`ShadSheet`, bottom) | Loom name, then "Running" or "Paused at H:MM:SS". Rows: Rename, Reset to 0:00:00, a separator, and Delete in red. |
| **Confirmations** (`ShadDialog.alert`) | Delete: "Delete '<name>'?" / "Its tracked time (H:MM:SS) will be lost. This can't be undone." Reset: "Reset '<name>'?" / "The timer stops and goes back to 0:00:00." The action button sits on top (destructive for Delete, primary for Reset), with Cancel (outline) below. |
| **Notices** (`ShadToast`) | Save failed: destructive toast, "Couldn't save" / "Changes may be lost if the app closes." Recovered data: default toast, "Saved data couldn't be read" / "A backup was kept and Loom started fresh." |

## Constraints

- Pin `shadcn_ui: ^0.59.0`. The 0.x caret keeps it below 0.60, so breaking upgrades only happen deliberately.
- Must keep working on Flutter 3.41.6 / Dart 3.11.4.
- Behaviour, storage format and copy semantics stay the same as v1, except for the copy listed above.
- Icon-only buttons get semantics labels ("New loom", "Start", "Pause", "More"), which help both accessibility and the widget tests.

## Left to the builder

Exact spacing values, the ShadCard/ShadSheet parameters needed to match the mockups, and how the toast is reached from `HomeScreen`.
