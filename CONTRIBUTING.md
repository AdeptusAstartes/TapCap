# Contributing to TapCap

Thanks for helping. If you find a bug you can fix, or there's a feature you want in TapCap, send a pull request. It can
be anything, not only a new style or effect.

A lot of care went into TapCap, down to the smallest details, and contributions should get the same care. Use any AI
tools you like, since TapCap was built with one. But think your change through: how it fits with the rest of the app,
what happens when something goes wrong, and the small details that make it nice to use. Whatever you use, you're
responsible for the code: read it, understand it, and test it before you send it.

This covers how to build TapCap, how to add a preset, style, or effect, how to run the tests, and what a pull
request needs.
How the code is organized, and the rules for writing it, are in [AGENTS.md](AGENTS.md): it's written for
coding agents and for people alike, so read it before changing code. Claude Code, Codex, Cursor, and most other agents
read it by themselves. In Claude Code, that takes version 2.1.277 or later, and adding a `CLAUDE.md` or
`CLAUDE.local.md` of your own stops it.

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

## Adding a preset, style, or effect

These are an easy place to start, and a preset is the easiest of the three:

- A **style** is a shape and how it moves, such as Ring or Fire.
- A **preset** is one finished look within a style, such as Ring's Pop or Fire's Blaze.
- An **effect** is added on top of a style, such as Neon or Ripple.

### Why presets repeat themselves

Open two preset files and you'll see a lot of the same lines. That's on purpose. **To know what a preset does, you
open one file.** Its look, every setting the editor shows for it, and how each effect is tuned for it are all there.

It didn't start out that way. Settings that most styles had in common were listed once in the app and shown for
nearly every preset. Some of them did nothing. Pop had a Fill opacity slider, and Pop has no fill. If you were adding
a preset, nothing told you that would happen.

Writing everything out fixes that, and makes presets easier to add:

- **Only the settings a preset lists are shown,** so there's nothing to remember to hide.
- **Presets don't depend on each other.** Changing one can't change another, and two presets can give the same
  setting different ranges.
- **You can copy one and change it.** A new preset needs no code in the app.

The cost is that changing a setting everywhere means changing several files. That's a fair price for code you can
read from top to bottom, so please don't move the repeated parts somewhere shared.
[Styles and presets](Sources/TapCapCore/Styles/README.md) has the full explanation. Read it before you add a style
or a preset.

### A preset

1. Copy the closest preset in the style's folder, such as `Sources/TapCapCore/Styles/Ring/RingPopPreset.swift`.
   Name the file and its type after the style and the preset.
2. Change its name, its look, the settings it shows, and its effect tuning. List only settings that do something.
3. Add it to the style's `presets` or `presetGroups`.

### A style

1. Make a folder for it in `Sources/TapCapCore/Styles/`, with a type that conforms to `Indicator` and at least one
   preset. One preset has to be the style's own look, `tuned`.
2. Add a case for it to `IndicatorKind`, in `Indicator.swift`, and its type to `IndicatorKind.indicator`.
3. If it has settings of its own, add a property for them to `TouchStyle`.
4. To offer an effect on it, add the style to that effect's `styles`.

### An effect

[Drawing a touch](Sources/TapCapCore/Drawing/README.md) explains how effects are drawn.

1. Write its file in `Sources/TapCapCore/Effects/`, with a type that conforms to `TouchEffect`, or to
   `Distortion` if it redraws the app's own pixels. Its Metal code goes in the same file.
2. In `Effect.swift`, add a case for it to `Effect`, its type to `Effect.type`, and a property for it to
   `EffectSettings`.
3. List the styles that offer it in its `styles`. Include only the ones you've tuned it to look good on.

### Then, for all of them

- Add the names people see to `App/CoreNames.xcstrings`: the name of the preset, style, or effect, and the
  names of its settings and their headings.
- Each new setting has a **?** button that explains it. Write the explanation in `App/Localizable.xcstrings`, as
  `setting.<id>.help`.
- Run `swift test`. It fails if a preset shows a setting that changes nothing, or a setting has no name or
  explanation.
- Try it in the app on taps, long presses, and swipes.
- Run `Scripts/make-showcase.sh` to add it to the docs. Describe a new style or effect in the script first, and add
  a new effect to its `LIGHTING` or `DISTORTIONS` list.

## The app's text

All the text people see in the Mac app is in `App/Localizable.xcstrings`, none of it in the Swift code.

- **To change wording,** edit it in the catalog. The code doesn't change.
- **To add text,** add it to the catalog by hand first, with a key by feature (`takes.empty`) and a comment
  that tells a translator where it shows. Then use the symbol Xcode makes from the key: `Text(.takesEmpty)`.
  Xcode won't add it for you: its string extraction is turned off.
- **Write whole sentences,** not pieces put together in code, and give counts a singular and a plural.
- **A new style, preset, effect, or setting** in TapCapCore also needs its name in `App/CoreNames.xcstrings`.

[App/README.md](App/README.md#the-apps-text) has the details. Translations aren't being taken yet, because
the wording isn't final.

## Tests

The Package and App suites run with just Xcode. Tests that need the Android SDK and a Java, or a booted iOS simulator,
skip themselves and say why when those are missing.

| Suite | Command | What it covers |
|---|---|---|
| Package | `swift test` | TapCapCore, and the built TapCap CLI (`Tests/CLITests`), with no devices. Fast. |
| App | `xcodebuild -project TapCap.xcodeproj -scheme TapCap test -only-testing:TapCapTests` | The app's ViewModels, with no window, in seconds. |
| UI | `xcodebuild -project TapCap.xcodeproj -scheme TapCap test -only-testing:TapCapUITests` | That the window is wired up. They take a few minutes and take over the mouse and keyboard, so leave the Mac alone while they run. The one that records a take skips itself unless an Android emulator is running. |
| Takes | `Scripts/test-takes.sh` | Real takes of `TestBed/`'s apps on a running simulator and emulator, checking every touch. |

In Xcode, ⌘U runs the App and UI suites. The take tests need a running simulator and emulator, and the
maintainer runs them.

The tests check that TapCap works, never how it looks: no tests of layout, sizes, or design. The app's tests
run on a home folder and a bundle ID of their own, so they never see or change your projects, takes, or
settings.

### CI

The [Tests](.github/workflows/tests.yml) workflow runs on every pull request and every push to master. It
runs the Package and App suites, on GitHub's macOS image with the newest released Xcode, and there nothing
skips. The take tests need an Android emulator, which GitHub's Macs can't run, and the UI tests take over
the Mac's screen and record a take on an emulator, so neither runs in CI.

Changes to only the docs (`docs/`, `README.md`, `CONTRIBUTING.md`), the release notes, or the version don't run the
tests, on a pull request or on master. Merging one of the maintainer's own pull requests doesn't repeat the tests it
passed, unless master has code they didn't cover.

## Pull requests

Changes reach master through pull requests, and a pull request can merge once the Tests check passes.

- **Keep it to one change**, with tests that show it works.
- **Changing a test bed** (`TestBed/`, `TestProjects/`) means changing the tests that use it, and its
  README, in the same pull request.
- **Update the docs it makes wrong.** A domain folder's `README.md` explains how that code works, for
  contributors. The user docs are in `docs/`. If your change alters what people see or do, update the
  page that describes it.
- **No real data in fixtures:** no real app bundle IDs, names, or other personal data. Use placeholders
  such as `com.example.app`.
- **Never change someone's project to make TapCap work.** TapCap doesn't edit the apps or tests it records.

## The docs

The user docs are plain HTML and CSS in `docs/`, published by GitHub Pages from master. There's no build
step: open a page in a browser to see it. Every page uses `site.css` and `site.js`, and the same header.

`docs/styles.html` and `docs/Media/` are made by `Scripts/make-showcase.sh`, so don't edit them by hand.
Run it after changing a style, a preset, or a default. `Scripts/make-showcase.sh --page-only` writes the page
again without rendering the clips, for changes to the page alone.
