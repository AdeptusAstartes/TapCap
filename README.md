# TapCap

[![Tests](https://github.com/AdeptusAstartes/TapCap/actions/workflows/tests.yml/badge.svg)](https://github.com/AdeptusAstartes/TapCap/actions/workflows/tests.yml)

> [!NOTE]
> Vibe-coded with ❤️ by Claude Code. Guided every step of the way by an expert software developer.

TapCap records your app in an iOS simulator or Android emulator, and draws every touch on it.

Touches made by a UI test or a Maestro flow happen inside the simulator, so a screen recording never shows
them. TapCap finds them, and draws each tap, swipe and long press in the style you choose.

<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ring-filled"><img src="docs/Media/Styles/ring-filled.png" width="160"></a><br>Ring</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#halo-soft"><img src="docs/Media/Styles/halo-soft.png" width="160"></a><br>Halo</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#sonar-ping"><img src="docs/Media/Styles/sonar-ping.png" width="160"></a><br>Sonar</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ring-burst-pop"><img src="docs/Media/Styles/ring-burst-pop.png" width="160"></a><br>Ring Burst</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#fire-collide"><img src="docs/Media/Styles/fire-collide.png" width="160"></a><br>Fire</td></tr></table>

Every style, preset and effect, playing: [the styles page](https://adeptusastartes.github.io/TapCap/styles.html).

## What it does

A take is one recording. Whatever touches the screen during it is drawn:

| | iOS simulator | Android emulator |
|---|---|---|
| Maestro flows | Yes | Yes |
| The platform's own UI tests | XCUITest | Espresso and UI Automator |
| You, by hand | Yes | Yes |

To record by hand, choose File ▸ New Manual Recording…, start a take, and use the simulator or emulator in
its own window. TapCap records your touches until you stop the take.

Every take gives you the recording, the touches alone on a transparent layer for your video editor, and the
two combined. It can also make App Store previews, and square and 16:9 versions. Everything the app does,
the `tapcap` command does too, from Terminal or a script.

## Install

TapCap needs macOS 26 or later, with Xcode for iOS simulators, Maestro for Maestro flows, and Android
Studio for Android emulators.

It hasn't had its first release yet. When it does, you'll install it with Homebrew or from a disk image on
the [Releases](https://github.com/AdeptusAstartes/TapCap/releases) page. Until then, build it from source.
<!-- Homebrew: the cask command goes here once it's published. -->

## Docs

- [Get Started](https://adeptusastartes.github.io/TapCap/getting-started.html): requirements, installing, and your first take
- [Projects](https://adeptusastartes.github.io/TapCap/projects.html): what TapCap finds in your folder, and the project file
- [Recording](https://adeptusastartes.github.io/TapCap/recording.html): devices, taking, the live view and your takes
- [Customizing](https://adeptusastartes.github.io/TapCap/customizing.html): color, presets, effects and Advanced
- [Outputs](https://adeptusastartes.github.io/TapCap/outputs.html): the three videos, App Store previews, square and 16:9
- [Command Line](https://adeptusastartes.github.io/TapCap/command-line.html): the `tapcap` command
- [Help](https://adeptusastartes.github.io/TapCap/help.html): limits, and what to do when a take fails

## Build from source

```bash
git clone https://github.com/AdeptusAstartes/TapCap.git
cd TapCap
open TapCap.xcodeproj
```

Run the TapCap scheme. No Apple developer account is needed: builds are signed ad hoc. To keep macOS from
asking again for TapCap's permissions after every build, copy `Config/Signing.local.xcconfig.example` to
`Config/Signing.local.xcconfig` and put your team ID in it. Git ignores that copy.

The command-line tool builds on its own with `swift build`, and runs with `swift run tapcap --help`.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for building, the tests, and pull requests.

## License

MIT. See [LICENSE](LICENSE).
