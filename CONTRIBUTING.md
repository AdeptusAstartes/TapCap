# Contributing to TapCap

Thanks for helping. This covers building TapCap, running its tests, and what a pull request needs.
How the code is organized, and the rules for writing it, are in [CLAUDE.md](CLAUDE.md): it's written for
Claude Code and for people alike, so read it before changing code.

## Building

You need a Mac with Apple silicon, macOS 26 or later, and Xcode. Maestro and Android Studio are only needed to record with them.

```bash
git clone https://github.com/AdeptusAstartes/TapCap.git
cd TapCap
open TapCap.xcodeproj
```

Build and run the TapCap scheme with the **Debug** configuration. The Testing configuration is only for the
tests.

The package builds on its own, too:

```bash
swift build
swift run tapcap --help
```

### Signing

Every target is signed through `Config/Signing.xcconfig`. It signs ad hoc by default, so no Apple developer
account is needed. But an ad hoc build is new to macOS every time, so macOS forgets the permissions you gave
TapCap and asks again after each build. To sign as yourself:

```bash
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig
```

Put your team ID in the copy. Git ignores it, so your team stays on your Mac. **Never put a team in
`TapCap.xcodeproj`.**

## The app's text

All the text people see in the Mac app is in `App/Localizable.xcstrings`, none of it in the Swift code.

- **To change wording,** edit it in the catalog. The code doesn't change.
- **To add text,** add it to the catalog by hand first, with a key by feature (`takes.empty`) and a comment
  that tells a translator where it shows. Then use the symbol Xcode makes from the key: `Text(.takesEmpty)`.
- **Write whole sentences,** not pieces put together in code, and give counts a singular and a plural.
- **A new style, preset, effect or setting** in TapCapCore also needs its name in `App/CoreNames.xcstrings`.

[App/README.md](App/README.md#the-apps-text) has the details. Translations aren't being taken yet, because
the wording isn't final.

## Tests

The Package and App suites run with just Xcode. Tests that need the Android SDK and a Java, or a booted iOS simulator,
skip themselves and say why when those are missing.

| Suite | Command | What it covers |
|---|---|---|
| Package | `swift test` | TapCapCore, and the built TapCap CLI (`Tests/CLITests`), with no devices. Fast. |
| App | `xcodebuild -project TapCap.xcodeproj -scheme TapCap test -only-testing:TapCapTests` | The app's ViewModels, with no window, in seconds. |
| UI | `xcodebuild -project TapCap.xcodeproj -scheme TapCap test -only-testing:TapCapUITests` | That the window is wired up: four tests, about three minutes. They take over the mouse and keyboard, so leave the Mac alone while they run. The one that records a take skips itself unless an Android emulator is running. |
| Takes | `Scripts/test-takes.sh` | Real takes of `TestBed/`'s apps on a running simulator and emulator, checking every touch. |

In Xcode, ⌘U runs the App and UI suites. The take tests need a running simulator and emulator, and the
maintainer runs them.

The tests check that TapCap works, never how it looks: no tests of layout, sizes or design. The app's tests
run on a home folder and a bundle ID of their own, so they never see or change your projects, takes or
settings.

### CI

The [Tests](.github/workflows/tests.yml) workflow runs on every pull request and every push to master. It
runs the Package and App suites, on GitHub's macOS image with the newest released Xcode, and there nothing
skips. The take tests need an Android emulator, which GitHub's Macs can't run, and the UI tests take over
the Mac's screen and record a take on an emulator, so neither runs in CI.

A change that touches only the docs (`docs/`, `README.md`, `CONTRIBUTING.md`) doesn't run the tests.

## Pull requests

Changes reach master through pull requests, and a pull request can merge once the Tests check passes.

- **Keep it to one change**, with tests that show it works.
- **Changing a test bed** (`TestBed/`, `TestProjects/`) means changing the tests that use it, and its
  README, in the same pull request.
- **Update the docs it makes wrong.** A domain folder's `README.md` explains how that code works, for
  contributors. The user docs are in `docs/`. If your change alters what people see or do, update the
  page that describes it.
- **No real data in fixtures:** no real app bundle IDs, names or other personal data. Use placeholders
  such as `com.example.app`.
- **Never change someone's project to make TapCap work.** TapCap doesn't edit the apps or tests it records.

## The docs

The user docs are plain HTML and CSS in `docs/`, published by GitHub Pages from master. There's no build
step: open a page in a browser to see it. Every page uses `site.css` and `site.js`, and the same header.

`docs/styles.html` and `docs/Media/` are made by `Scripts/make-showcase.sh`, so don't edit them by hand.
Run it after changing a style, a preset or a default. `Scripts/make-showcase.sh --page-only` writes the page
again without rendering the clips, for changes to the page alone.
