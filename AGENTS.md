# AGENTS.md

Guidance for coding agents, and for people, working in this repository.

[CONTRIBUTING.md](CONTRIBUTING.md) isn't loaded for you. Read the part that covers your task before you start:

- **Adding a preset, style, or effect:** every file to add or change, in order, the names and help text it needs, and how to get it into the docs.
- **Adding or changing text in the app:** how to add it to the string catalogs.
- **Running tests:** what each suite covers, what it needs, and which ones take over the Mac.
- **Signing:** how to build with your own team without putting it in the project.
- **Changing the user docs:** which pages are generated and must not be edited by hand.
- **Committing, or opening a pull request:** one change at a time, with tests, updated docs, and no real app names or bundle IDs in fixtures.

## Project

TapCap draws touch indicators (taps, swipes, long presses, pinches) for iOS Simulator recordings made with Maestro flows or XCUITests. Their touches are injected inside the simulator, so screen recorders can't see them; TapCap reads them from the simulator's own log (see `Touches/RecapLog.swift`) and draws them as a separate transparent video (ProRes 4444 with alpha) that lines up with the recording, plus the recording with the touches drawn in.

It's a Swift package plus an Xcode project for the app:

- `Sources/TapCapCore`: everything shared — log parsing, the style model, the Metal renderer, video writing, the simulator and Maestro, and TapCap files and takes.
- `Sources/tapcap`: the command-line tool.
- `App` and `TapCap.xcodeproj`: the Mac app (Xcode's newer `project.xcproj` format; edit it with Xcode or `xcrun xcodeproj`). It links `TapCapCore` from the package, and `Scripts/embed-cli.sh` builds `tapcap` and puts it in the app as `Contents/Helpers/tapcap` (not `Contents/MacOS`, where it would collide with the app's own `TapCap` on a case-insensitive disk). The app runs that CLI for actions (takes, exports, the takes list), so the two have the same features by construction. The style editor and its live preview use `TapCapCore` directly.
- `Tests/TapCapCoreTests`: Swift Testing tests.

Requirements: a Mac with Apple silicon, macOS 26 or later, Xcode, and Maestro.

## Build and test

```bash
swift build
swift test
swift run tapcap --help
xcodebuild -project TapCap.xcodeproj -scheme TapCap build
```

Or open `TapCap.xcodeproj` in Xcode and run the TapCap scheme.

## Development philosophy

- **Simplicity:** write simple, straightforward code.
- **Readability:** make code easy to understand.
- **Maintainability:** write code that's easy to update.
- **Performance:** consider it, without sacrificing readability.
- **Less code is less debt:** keep the footprint small.
- **Comments are good,** especially where logic is complex or branches. Say why, not just what.

## Architecture: MVVM

- **View**: renders state and forwards user actions. Never mutates state directly.
- **ViewModel**: `@MainActor @Observable` classes that own a screen's state and decide what happens. Simple logic can live here; anything complicated belongs in a Manager, which the ViewModel calls. Views reference them as plain properties (Observation tracks access, so no property wrapper is needed); use `@Bindable` only where two-way binding is needed. A screen's state is a nested `enum ViewState: Equatable` held in `private(set) var viewState`, and views `switch` on it.
- **Manager**: owns the business logic and does the domain work: files, processes, networking, the simulator, rendering, parsing an Xcode project. ViewModels call Managers; Views never do.

**Flow:** View → ViewModel → Manager

- Views are dumb: they render state and call ViewModel methods.
- Not every view needs a ViewModel. A small view that only shows what it's given doesn't.
- Prefer calling ViewModel methods over closure callbacks between views. A closure on a child view can be fine, to avoid passing a ViewModel around, but ask the maintainer first.
- Use an existing Manager rather than creating a new one when the work belongs to its domain.
- Whether a Manager is a singleton is the maintainer's call: ask, never assume either way.

## Where files go

- `App/<Feature>/`: a feature's views and ViewModels together (`App/Takes/`, `App/StyleEditor/`).
- `App/Views/`: views more than one feature uses.
- `App/Managers/`: the Managers only the app needs.
- `Sources/TapCapCore/<Domain>/`: domain code the CLI and the app share, one folder per domain.
- `Sources/tapcap/Commands/`: one file per command.
- `Sources/tapcap/MCP/`: the tools AI agents use (`tapcap mcp`). They call the same code as the commands. Standard output belongs to the protocol there, so nothing may print to it.
- One main type per file, named after it. Small types that only serve it (its error, a row's menu) can stay with it.
- What passes between the CLI and the app is `CommandEvent` (`Sources/TapCapCore/CommandLine/`), used by both sides.
- A domain folder can have a `README.md` that explains how it works: `App`, and in TapCapCore `Android`, `Devices`, `Drawing` (which covers `Effects` and `Rendering` too), `Runners`, `Styles`, `Takes`, `Touches`, and `XcodeProjects`. Read it before changing that code, and update it when a change makes it wrong.
- **Always exclude READMEs from the build, in the same change that adds them.** They're for people reading the code, not for the product:
  - Under `Sources/` or `Tests/`: add the path to that target's `exclude` in `Package.swift`.
  - Under `App/`: select it in Xcode and turn off its target membership. Otherwise it's copied into the app's resources, and a second README would collide with the first.
- The app's folder is synchronized with the Xcode project: new files are picked up automatically, so never add them to the project by hand.

## The app's text

- Never write text people see in the app's Swift code. It goes in `App/Localizable.xcstrings`, added by hand, with a key by feature (`takes.empty`) and a comment that tells a translator where it shows. Xcode makes a symbol from the key: `Text(.takesEmpty)`, or `String(localized: .takesEmpty)` where a `String` is needed. Xcode's string extraction is turned off, so nothing adds missing text to the catalog for you.
- Write whole sentences, never ones put together from pieces, and give counts a singular and a plural.
- Names from TapCapCore that the app shows (styles, presets, effects, their settings) stay in English there, and each needs an entry in `App/CoreNames.xcstrings`. A setting also needs a sentence saying what it does, in `App/Localizable.xcstrings` under `setting.<id>.help`; a test checks that each has one.
- The CLI's text stays in its code, in English.
- `App/README.md` has the details.

## Writing

- **Always use the Oxford comma:** "taps, swipes, and long presses". This goes for everything: the app, the CLI, the docs, READMEs, comments, and commit messages.

## Styles and effects

Each style is one folder and each effect is one file, holding everything about it: its settings, its controls in the editor's Advanced panel, when it happens, how it draws, a style's presets, and an effect's Metal code. **The preset files repeat themselves on purpose:** you can tell everything about a preset by reading its one file, and changing it can't change another. `Styles/README.md` explains why; read it before changing how styles or presets are put together.

- **Styles** (`Sources/TapCapCore/Styles/`) conform to `Indicator`. A style's folder has the style (`Ring/Ring.swift`) and its presets beside it, named after both (`Ring/RingPopPreset.swift`). To add one: write its file and its presets', add a case to `IndicatorKind` with its type in `IndicatorKind.indicator`, and, if it has settings of its own, a property for them on `TouchStyle`.
- **Presets** conform to `StylePreset`: one type each, in its own file, with its whole look, the settings it shows, and its tuning of each effect. Its code never refers to another preset's. To add one: copy the closest preset's file, change it, and add it to the style's `presets` or `presetGroups`.
- **Controls:** each preset writes out every setting the editor shows for it: which kind of control it gets (`.slider`, `.stepper`, `.toggle`, `.trailMenu`), its name, and its range. Never move them somewhere shared, however alike they look. Nothing shows unless it's listed, and the app knows nothing about any one setting. A setting that only matters sometimes (Bounce, when Spring is on) says so with `when`. A test fails if a setting that shows changes nothing drawn.
- **Effects** (`Sources/TapCapCore/Effects/`) conform to `TouchEffect`; every hook has a default, so an effect implements only what it uses. To add one: write its file, add a property for it to `EffectSettings`, and a case to `Effect` with its type in `Effect.type`. Its `styles` say which styles offer it (effects are curated: only where they've been tuned to look good).
- **Distortions** (effects that redraw the app's pixels) conform to `Distortion`. Each has its own draw struct and GPU pipeline: its `shaderSource` defines the struct and a vertex and fragment function named after it (`rippleVertex`, `rippleFragment`), and it adds draws with `TouchFrame.add(distortion:draw:)`. Only one distortion is on at a time.
- `TouchComposer` keeps only the timing every touch shares and puts the pieces together; `TouchMoment` is what styles and effects draw from. Renaming or moving a setting needs a step in `Upgrades.swift`, so older TapCap files and takes still load.

## Devices, runners, and touch sources

- **Devices** (`Sources/TapCapCore/Devices/`) conform to `Device`: what a take is recorded on, and the only place platforms differ. A device gives its screen's size, makes its recording, shows its screen live, picks the touch source for a runner, and finds anything running on it that would make a take fail. iOS simulators are in `Simulator/`, Android emulators in `Android/`.
- **Runners** (`Sources/TapCapCore/Runners/`) conform to `TestRunner`: what runs the test during a take (Maestro, XCUITest, or `ManualRunner` for touches made by hand). A runner that `builds` is built before recording starts. A runner checks its target, gives its tool's version, finds and stops anything left running on the device that would make a take fail, starts the test (`TestRun`: start, interrupt like Ctrl-C, wait for pass or fail), and cleans up after the take. `TapCapFile.runner` picks it, and `RunnerKind.platforms` says what each kind can record on.
- **Touch sources** (`Sources/TapCapCore/Touches/`) conform to `TouchSource`: where a take's touches come from. A source watches while the test runs (touches are shown live) and gives the take's touches once it's over, before the runner cleans up. `TakeSession` puts the device, the runner, and the source together.

## Xcode projects

`Sources/TapCapCore/XcodeProjects/` finds projects, schemes, and tests, behind `XcodeProjectManager`. Listing tests takes a build, so lists are saved and only rebuilt when the files that decide them change. Read its `README.md` before changing it, and update the README when the behavior changes.

## Code style

- Swift 6 with approachable concurrency, and **nonisolated** as the default isolation (not `MainActor`), in the package and the app. Mark ViewModels `@MainActor` explicitly. With approachable concurrency a nonisolated `async` function runs on its caller's actor, so heavy work in `TapCapCore` (rendering, reading video, parsing logs) is marked `@concurrent`.
- Use async/await for asynchronous work, not completion handlers.
- Follow Swift's naming conventions.
- Never use shorthand closure parameters (`$0`, `$1`); always name them.
- Never use unnamed function parameters (`_`); every parameter has an external label.
- Always use the one true brace style (1TBS): the opening brace goes on the same line as its statement, `else` and `catch` go on the same line as the closing brace before them (`} else {`), and every body has braces, even a single line.
- Never collapse a closure onto one line; always expand it.
- Never write one-line `guard` statements (`guard condition else { return }`); expand the `else` block, and leave a blank line after the guard's closing brace.
- Leave a blank line after control blocks (`if`, `for`, `switch`, `while`) when more code follows, and a blank line before a comment.
- Use explicit `self.` for members.
- All properties (including static ones) go at the top of a type; functions come after.
- No blank line after `// MARK: -` comments.
- Custom `ViewModifier`s always get a `View` extension, so call sites read like built-in modifiers (`.paneBorder()`, never `.modifier(PaneBorder())`).
- No hand-written `Codable` (`init(from:)`, `encode(to:)`, explicit `CodingKeys`) unless there's truly no other way. Use synthesized `Codable`, with optionals or property defaults for fields that may be absent. Hand-write a coder only for what can't be avoided, such as polymorphic payloads or a format that can't map to properties. If it would only paper over an inconsistency in a format we own, fix the format.
- New files, and files fully rewritten, get the standard header, with the current date as M/D/YY and no name:

  ```swift
  //
  //  FileName.swift
  //  TapCap
  //
  //  Created on 12/15/26.
  //
  ```

## Tests

- `swift test`: the package's tests. Fast, and they need no devices.
- `Scripts/test-takes.sh`: records real takes of `TestBed/`'s apps on a running simulator and emulator, and checks every touch against what the apps say they got.
- `xcodebuild -project TapCap.xcodeproj -scheme TapCap test -only-testing:TapCapTests`: the app's ViewModels, with no window, in seconds. They open the test beds (`TestBed/`, `TestProjects/`) every way a person can and check the app finds what's in them, in the form the left panel shows it. This is where the app's behavior is tested.
- `xcodebuild -project TapCap.xcodeproj -scheme TapCap test -only-testing:TapCapUITests`: that the window is wired up (menus, the Open panel, sheets, Record Take). They take a few minutes and take over the mouse and keyboard, so they need the Mac to themselves. Keep them few: whatever can be checked without the window goes in `TapCapTests`. In Xcode, ⌘U runs both.
- **`TestBed/` is used for more than tests, so no test may depend on what else is in it:** adding a flow, a test, or a project file there must not break one. `TestProjects/` is only for tests, so its lists are exact.
- **Changing something a test uses in a test bed means changing the test, in the same change:** the fast tests' expected lists, the take tests' touch counts, and the test bed's README.
- Tests check that TapCap works, never how it looks: no tests of layout, sizes, or design.
- The app's tests run it on a home folder of its own (`CFFIXED_USER_HOME`, set in the scheme and by `TapCapApp.launch`), so they never see or change anyone's projects or takes. That doesn't move preferences, so the tests also run the Testing build configuration, whose bundle ID is its own (`com.nativitymobile.tapcap.tests`): they never see or change anyone's settings either. The Testing configuration is only for tests; build and run the app with Debug.

## Release notes

Each version has a file, `ReleaseNotes/<version>.md`, which TapCap's update window and the GitHub release both show. A release stops without one. Add to the next version's file as you go: a commit that changes something people would notice includes its line in the notes. Before the release, the maintainer goes over the whole list, adding and removing things. To write it:

- Before that last pass, check the list against every commit since the last version's tag (`git log <last tag>..HEAD`), in case something was missed.
- Include only what they'd notice: new features, changes, and fixes. Leave out refactoring, tests, CI, and code comments.
- Write a short bulleted list, most important first, in plain words. Say what TapCap does now, not how the code changed. No title: the version is already shown above it. Group a long list under a few headings.
- The maintainer has the last word on it before the release.

## Things to keep in mind

- Log wording isn't a stable API: Maestro's driver log (`DriverLog.swift`), the simulator's recap log (`RecapLog.swift`), XCTest's gesture steps (`XCTestActionLog.swift`), and backboardd's touches (`BackBoardLog.swift`). Everything that depends on each lives in its one file, with tests built from real log lines.
- The live simulator view uses CoreSimulator, a private Apple framework (as Simulator.app and idb do). Everything that touches it lives in `SimulatorScreen.swift`, which fails with an error rather than guessing; the app falls back to a screenshot.
- TapCap never redirects or copies Maestro's output, and never writes into a folder Maestro owns.
- Test fixtures must not contain real app bundle IDs, names, or other personal data; use placeholders such as `com.example.app`.
- A project (the folder, Xcode project, or flow someone opens) has one project file (`*.tapcap`, JSON inside; the code calls it `TapCapFile`) and one style for all its tests. People choose where it's saved, so never look for it beside the project: `ProjectFileManager` knows where each one is.
- TapCap files are always written in full (every setting), so users can see and edit everything.
