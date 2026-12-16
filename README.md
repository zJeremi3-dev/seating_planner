# Seating Plan Randomizer

![CI](https://github.com/zJeremi3-dev/seating_planner/actions/workflows/ci.yml/badge.svg)

A local-first Flutter desktop app that generates seating plans for school classes — desks, students, "must not sit together" / "should sit together" rules, fixed seats, and a randomizer that respects all of them. Everything runs and is stored entirely on-device, in German or English.

Originally built as a practical tool for a teacher; rebuilt from a single 3000-line file into a properly layered, unit-testable app.

## Features

- Drag & drop desk layout on a DIN A4-shaped canvas (1-seat and 2-seat desks, horizontal or vertical)
- **Rotate mode**: turn any desk in whole degrees by dragging it around its center, with a live angle readout (arc + degree badge). Double-click resets a desk to 0°. Desks stop before colliding with other desks, are kept inside the canvas, and names stay upright
- Student list with per-student **fixed seats** (pin a student to specific seats and/or whole rows)
- **Taboo pairs** (must not sit next to each other - also diagonally within groups of desks pushed together, and for rotated desks) and **favorite pairs** (should share a desk; on groups of single-seat desks a directly neighboring desk counts)
- One-click **randomizer** that satisfies fixed seats, favorites and taboo rules (backtracking with a bounded number of attempts)
- **Swap mode** to manually exchange two students after generating a plan
- Multiple classes, each with its own desks/students/rules, reorderable and renameable
- PDF export / printing of the current plan
- **Dark mode** (Settings -> Dark mode): the whole app, including the plan canvas, switches to a dark theme. The printed PDF always stays light
- Settings: language (German/English), dark mode, trash-can/grid/class-label toggles
- Fully responsive: the whole board (grid, desks, trash can, class label) scales together to fit any window size

## Tech stack

- **Flutter** — UI framework
- **Riverpod** — state management (`ChangeNotifierProvider` wrapping plain `ChangeNotifier` controllers)
- **shared_preferences** — local persistence
- **pdf** / **printing** — PDF export
- **reorderable_grid_view** — drag-to-reorder class list

## Architecture

```
lib/
  models/      Pure data classes (SeatTable, FixedSeat, TabooPair, FavoritePair, SchoolClass) + TableGeometry (rotated-desk geometry: corners, bounds, overlap, distances)
  data/        Static config (AppConfig, light/dark PlanPalette) + persistence (DataManager) + PDF export
  l10n/        AppStrings (DE/EN), help/manual content, controller-message translation
  state/       SeatingController, ClassesController, SettingsController (all UI-independent) + Riverpod providers
  widgets/     Reusable, dumb UI pieces (TableWidget, GridPainter, TrashCan)
  app/         Screen composition (HomePage, button bar, stats bar, canvas, help dialog)
  settings/    Settings dialog
  modules/     Student-list editor, pair editor, seat-selection dialog, class editor
```

The guiding principle: each layer has exactly one reason to change. `SeatingController` (desks/students/rules/randomizer) and `ClassesController`/`SettingsController` know nothing about `BuildContext` or any Flutter widget — user feedback is reported as plain string codes via a callback and turned into localized `SnackBar` text by the UI layer (`l10n/message_resolver.dart`). This is what makes the logic directly unit-testable without spinning up any UI. Riverpod's `ChangeNotifierProvider` exposes the controllers to the widget tree without manual prop-drilling.

Installer built with `Inno Setup`

### Saved data and compatibility

The display settings (including the dark mode flag) are stored as a list of booleans to which new values are only ever appended. Each desk stores its rotation as an extra `rotation` field. Plans and settings saved by earlier versions lack these fields and load with the defaults (0° rotation, light theme), so everything looks and behaves exactly as before. Older app versions simply ignore the extra fields.

## Download

Grab the latest Windows installer from the [Releases page](https://github.com/zJeremi3-dev/seating_planner/releases/latest).
Currently, Windows-only; other platforms may follow.

The app checks for updates automatically and can update itself in place.

## Getting started

```
flutter pub get
flutter run
```

## Testing

```
flutter analyze
flutter test
```

Not yet implemented — see [Known limitations](#known-limitations--roadmap).

## Licenses

This app bundles several open-source packages (Riverpod, shared_preferences, etc.), each under its own permissive license (MIT/BSD).
Full license texts are viewable in-app under **Settings → Licenses**.


## Known limitations / roadmap

- **Unit tests** for `SeatingController` (randomizer correctness, taboo/favorite/fixed-seat logic, row detection), persistence round-trips for `DataManager`, and widget tests for the editors - coming soon.
- Class/desk geometry (grid size, desk sizes, neighbor thresholds) lives in `AppConfig` as fixed pixel constants, matching the original design; the whole board is scaled as one unit via `FittedBox` rather than each element scaling independently.

## A note on the Windows security warning

Windows SmartScreen may warn that this installer is from an "unknown
publisher." This is expected for small open-source projects without a
paid code-signing certificate — it does **not** mean the file is
malicious. The installer is built automatically and transparently from
this repository's source via GitHub Actions (see `.github/workflows/release.yml`).

If you see the warning: click **"More info" → "Run anyway"**.