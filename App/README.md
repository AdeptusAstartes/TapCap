# The Mac app

The thing to understand first: **the app is a face on the command-line tool.** Recording, rendering,
listing, and deleting takes all run the `tapcap` command bundled inside the app. The two can't drift
apart, because there's only one implementation.

Drawing is the exception. The style editor and the live view call TapCapCore directly, because a style
change has to show on the next frame.

## View → ViewModel → Manager

- **Views** show state and pass on what the person does.
- **ViewModels** hold a screen's state and decide what happens.
- **Managers** do the work: running the CLI, files, the simulator, the GPU.

`AppViewModel` creates every ViewModel once and connects them. When something in one has to lead to
something in another (a take ending refreshes the list), that's written there, in one place, rather
than in either of them.

| Folder | What's in it |
|---|---|
| `Welcome/` | The welcome sheet: shown at every launch until Get Started is clicked, and from Help. It says what TapCap does, installs the `tapcap` command (`CommandLineToolManager`), and adds TapCap to AI agents. |
| `AIApps/` | Adding TapCap's MCP server and skill to AI agents (`AIAppManager`), shown in the welcome sheet and in Settings. What Claude Desktop installs is in `claude-extension/`, at the top of the repository. |
| `About/` | The About window. `Credits.rtf` is its list of libraries and licenses: add to it with each new library. |
| `MainWindow/` | The window: sidebar, center, and panes. |
| `Document/` | What's open, and opening it. |
| `Recording/` | Choosing a simulator or emulator, recording a take, and following it. |
| `Takes/` | The list of takes and what can be done with them. |
| `Playback/` | Playing a take's videos. |
| `Flows/` | The Maestro flows in the open project. |
| `UITests/` | The UI tests in the open project (see TapCapCore's `XcodeProjects/README.md`). |
| `AndroidTests/` | The Android tests in the open project. |
| `LiveSimulator/` | The device's screen, live, with touches drawn over it. |
| `StyleEditor/` | The Style Editor, on the right of the window, and its preview. |
| `Updates/` | Checking for new versions, with Sparkle (`UpdateManager`). Only release builds do. |
| `Settings/` | Settings for this Mac. How touches look is in the TapCap file instead. |
| `Fonts/` | Saira Semi Condensed, TapCap's typeface, and its license. `Views/BrandFont.swift` says where it's used. |
| `Managers/` | The work. |
| `Views/` | Views more than one feature uses. |

## The app's text

All of it is in `Localizable.xcstrings`; there's none in the code. Each string has a key by feature (`takes.empty`) and a comment that tells a translator where it shows, and Xcode makes a Swift name for it from the key: `Text(.takesEmpty)`, or `String(localized: .takesEmpty)` where a `String` is needed. Values go in by name (`%(count)lld touches` is `.takeTouches(count: 3)`), and counts have a singular and a plural.

- **To change wording,** edit it in the catalog. The code doesn't change.
- **To add text,** add it to the catalog by hand first, with a comment. Write whole sentences: ones put together from pieces can't be translated.
- **Xcode's string extraction is turned off** (Use Compiler to Extract Swift Strings, and Localized String SwiftUI Support), because every string is added by hand. Text written straight into a view still shows, but it never reaches the catalog, so it can't be translated. Leave both off: with only the first one off, Xcode warns about every `Text` with a variable in it.
- **Names from TapCapCore** (styles, presets, effects, their settings, a take's videos) are shared with the CLI, so they're in English there and looked up in `CoreNames.xcstrings` with `.core(name:)`. A new one needs an entry there.
- What the CLI reports (errors, warnings, build steps) is shown as it comes, in English.

## What's open

A project is a folder of flows and tests, an Xcode project, or a single flow, made with File ▸ New Project….
It has one TapCap file, with the style all its tests share and the test that was picked last, and File ▸ Open
Project… opens it again from that file. Choosing a place that's already a project offers to open it rather
than make a second. A new project gets a sheet asking which kind of test to record if it has more than one, its outputs, and
its takes folder (`ProjectSettingsSheet`), then a Save panel for its file, starting beside what it records.
File ▸ Project Settings… changes all of it, and moves the file. Only the chosen
kind is loaded, so opening a repository never builds something nobody asked for. Nothing else ever asks, least of all Record Take.

`DocumentViewModel` holds the file. Its `file` is nil until a test is picked, because most of the window
is about the picked test. Which file belongs to which project is `ProjectFileManager`'s job (TapCapCore),
so the CLI finds the same one.

## Talking to the CLI

`CLIManager` has a method for each command. It runs `tapcap … --json`, which prints one `CommandEvent`
per line. That type is in TapCapCore and both sides use it, so a change that breaks one side doesn't
compile. Stop sends the command what Ctrl-C would: during a take it ends the recording, and during a render, the
render.

An AI agent's takes show here too. The MCP server does the work itself, in its own process, and writes the same
events to a file while it's going on (`AgentWork`, in TapCapCore). `AppViewModel` watches for one, opens its
project in place of whatever was open, and `RecordingViewModel` follows it as if the app had started it. Stop
sends the server a signal. When an agent changes the style, the server asks for the Preview instead
(`AgentPreview`), so nothing is rendered until the person likes the look. `tapcap` in Terminal never opens a window.

## The live view

The device's `LiveScreen` (TapCapCore) gives its screen as it is now, and `MetalView` draws it with the
touches on top, 60 times a second. Outside a take, the touches are the mouse's (`MouseTouches`), for
trying out a style.

During a take, or a preview of one, they're the test's. Those reach TapCap a little after they happen, so the
live view can run behind the device by a set delay (none by default; it's in Settings). `ScreenHistory` keeps the
frames in between, and each touch is then drawn on the frame it belongs to. The videos are never
affected: they're rendered from the finished recording.
