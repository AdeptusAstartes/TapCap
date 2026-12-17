# CLAUDE.md

Guidance for Claude Code (and for human contributors) working in this repository.

## Project

Adept draws touch indicators (taps, swipes, long presses, pinches) for iOS Simulator recordings made with Maestro flows or XCUITests. Their touches are injected inside the simulator, so screen recorders can't see them; Adept reads them from the simulator's own log (see `Touches/RecapLog.swift`) and draws them as a separate transparent video (ProRes 4444 with alpha) that lines up with the recording, plus the recording with the touches drawn in.

It's a Swift package plus an Xcode project for the app:

- `Sources/AdeptCore`: everything shared — log parsing, the style model, the Metal renderer, video writing, the simulator and Maestro, Adept files and takes.
- `Sources/adept`: the command-line tool.
- `App` and `Adept.xcodeproj`: the Mac app (Xcode's newer `project.xcproj` format; edit it with Xcode or `xcrun xcodeproj`). It links `AdeptCore` from the package, and `Scripts/embed-cli.sh` builds `adept` and puts it in the app as `Contents/Helpers/adept` (not `Contents/MacOS`, where it would collide with the app's own `Adept` on a case-insensitive disk). The app runs that CLI for actions (takes, exports, the takes list), so the two have the same features by construction. The style editor and its live preview use `AdeptCore` directly.
- `Tests/AdeptCoreTests`: Swift Testing tests.

Requirements: macOS 26 or later, Xcode, and Maestro.

## Build and test

```bash
swift build
swift test
swift run adept --help
xcodebuild -project Adept.xcodeproj -scheme Adept build
```

Or open `Adept.xcodeproj` in Xcode and run the Adept scheme.

## Architecture: MVVM

- **View**: renders state and forwards user actions. Never mutates state directly.
- **ViewModel**: `@MainActor @Observable` classes that own all logic and mutable state for a screen. Views reference them as plain properties; use `@Bindable` only where two-way binding is needed. A screen's state is a nested `enum ViewState: Equatable` held in `private(set) var viewState`, and views `switch` on it.
- **Manager**: domain work (the simulator, Maestro, rendering, files). ViewModels call Managers; Views never do.

**Flow:** View → ViewModel → Manager

- Views are dumb: they render state and call ViewModel methods.
- Prefer calling ViewModel methods over closure callbacks between views.
- Make a Manager a singleton only when it really represents one shared resource (for example the GPU renderer), never by default.

## Styles and effects

Each style and each effect is one file that holds everything about it: its settings, presets or per-preset tuning, its controls in the editor's Advanced panel, when it happens, how it draws, and (for effects) its Metal code.

- **Styles** (`Sources/AdeptCore/Styles/`) conform to `Indicator`. To add one: write its file, add a case to `IndicatorKind` with its type in `IndicatorKind.indicator`, and, if it has settings of its own, a property for them on `TouchStyle`.
- **Effects** (`Sources/AdeptCore/Effects/`) conform to `TouchEffect`; every hook has a default, so an effect implements only what it uses. To add one: write its file, add a property for it to `EffectSettings`, and a case to `Effect` with its type in `Effect.type`. Its `styles` say which styles offer it (effects are curated: only where they've been tuned to look good).
- **Distortions** (effects that redraw the app's pixels) conform to `Distortion`. Each has its own draw struct and GPU pipeline: its `shaderSource` defines the struct and a vertex and fragment function named after it (`rippleVertex`, `rippleFragment`), and it adds draws with `TouchFrame.add(distortion:draw:)`. Only one distortion is on at a time.
- `TouchComposer` keeps only the timing every touch shares and puts the pieces together; `TouchMoment` is what styles and effects draw from. Renaming or moving a setting needs a step in `Upgrades.swift`, so older Adept files and takes still load.

## Runners and touch sources

- **Runners** (`Sources/AdeptCore/Runners/`) conform to `TestRunner`: what runs the test during a take (Maestro, XCUITest, or `ManualRunner` for touches made by hand). A runner that `builds` is built before recording starts. A runner checks its target, gives its tool's version, finds and stops anything left running on the device that would make a take fail, starts the test (`TestRun`: start, interrupt like Ctrl-C, wait for pass or fail), names its touch source, and cleans up after the take. `AdeptFile.runner` picks it.
- **Touch sources** (`Sources/AdeptCore/Touches/`) conform to `TouchSource`: where a take's touches come from. A source watches while the test runs (touches are shown live) and gives the take's touches once it's over, before the runner cleans up. `TakeSession` puts the runner, the source and the screen recording together.

## Code style

- Swift 6 with approachable concurrency, and **nonisolated** as the default isolation (not `MainActor`), in the package and the app. Mark ViewModels `@MainActor` explicitly. With approachable concurrency a nonisolated `async` function runs on its caller's actor, so heavy work in `AdeptCore` (rendering, reading video, parsing logs) is marked `@concurrent`.
- Never use shorthand closure parameters (`$0`, `$1`); always name them.
- Never use unnamed function parameters (`_`); every parameter has an external label.
- Never collapse a closure onto one line; always expand it.
- Never write one-line `guard` statements; expand the `else` block, and leave a blank line after the guard's closing brace.
- Leave a blank line after control blocks (`if`, `for`, `switch`, `while`) when more code follows, and a blank line before a comment.
- Use explicit `self.` for members.
- All properties (including static ones) go at the top of a type; functions come after.
- No blank line after `// MARK: -` comments.
- Custom `ViewModifier`s always get a `View` extension, so call sites read like built-in modifiers.
- No hand-written `Codable` (`init(from:)`, `encode(to:)`, explicit `CodingKeys`) unless there's truly no other way; use synthesized `Codable` with property defaults.
- File headers:

  ```swift
  //
  //  FileName.swift
  //  Adept
  //
  //  Created on 12/15/26.
  //
  ```

## Things to keep in mind

- Log wording isn't a stable API: Maestro's driver log (`DriverLog.swift`), the simulator's recap log (`RecapLog.swift`), XCTest's gesture steps (`XCTestActionLog.swift`) and backboardd's touches (`BackBoardLog.swift`). Everything that depends on each lives in its one file, with tests built from real log lines.
- The live simulator view uses CoreSimulator, a private Apple framework (as Simulator.app and idb do). Everything that touches it lives in `SimulatorScreen.swift`, which fails with an error rather than guessing; the app falls back to a screenshot.
- Adept never redirects or copies Maestro's output, and never writes into a folder Maestro owns.
- Test fixtures must not contain real app bundle IDs, names or other personal data; use placeholders such as `com.example.app`.
- Adept files (`*.adept.json`) are always written in full (every setting), so users can see and edit everything.
