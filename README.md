<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/Media/Logo/readme-dark.png, docs/Media/Logo/readme-dark@2x.png 2x">
    <img src="docs/Media/Logo/readme-light.png" srcset="docs/Media/Logo/readme-light@2x.png 2x" width="600" alt="TapCap">
  </picture>
</h1>

[![Tests](https://github.com/AdeptusAstartes/TapCap/actions/workflows/tests.yml/badge.svg)](https://github.com/AdeptusAstartes/TapCap/actions/workflows/tests.yml)

> [!NOTE]
> Vibe-coded with ❤️ by Claude Code. Guided every step of the way by an expert software developer.

**TapCap makes App Store previews, product demos and other videos of your app, with every touch drawn in. Use one
of the great-looking presets, or customize the touches any way you want.**

Recording an app by hand is a performance. Every tap and swipe has to be timed just right, and if you fumble one,
you start over. With TapCap, a UI automation does the performing. You decide what happens, and it plays out the
same way in every take. When your design changes, run it again.

A UI automation is anything that drives your app for you, whether that's a Maestro flow, an XCUITest, or an
Espresso or UI Automator test. It doesn't have to test anything. If you've never made one, an AI agent can write
you a Maestro flow in minutes.

*What a recording of an automation doesn't show is the touches.* Buttons press themselves and lists scroll on their
own. TapCap draws every tap, swipe and long press, in the right place at the right moment.

And they can look like almost anything. Start with one of five styles and 16 presets, from a clean ring to a ring
of fire. Light it up with neon, plasma or a shower of sparks. Send a ripple through your app as if the screen were
water, or put a glass lens under the finger that magnifies what it touches. Then make it your own: the color, size,
timing, trails and glow can all be adjusted, and you see each change as you make it.

<!-- Video: the same few seconds of an app, without touches and then with them. -->

## Styles and effects

<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ring-filled"><img src="docs/Media/Styles/ring-filled.png" width="160"></a><br>Ring</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#halo-soft"><img src="docs/Media/Styles/halo-soft.png" width="160"></a><br>Halo</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#sonar-ping"><img src="docs/Media/Styles/sonar-ping.png" width="160"></a><br>Sonar</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ring-burst-pop"><img src="docs/Media/Styles/ring-burst-pop.png" width="160"></a><br>Ring Burst</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#fire-collide"><img src="docs/Media/Styles/fire-collide.png" width="160"></a><br>Fire</td></tr></table>

<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#neon-ring-filled"><img src="docs/Media/Effects/neon-ring-filled.png" width="160"></a><br>Neon</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#plasma-ring-filled"><img src="docs/Media/Effects/plasma-ring-filled.png" width="160"></a><br>Plasma</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#sparks-ring-filled"><img src="docs/Media/Effects/sparks-ring-filled.png" width="160"></a><br>Sparks</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#glass-ring-filled"><img src="docs/Media/Effects/glass-ring-filled.png" width="160"></a><br>Glass</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ripple-ring-filled"><img src="docs/Media/Effects/ripple-ring-filled.png" width="160"></a><br>Ripple</td></tr></table>

The [styles page](https://adeptusastartes.github.io/TapCap/styles.html) plays every style, preset and effect.

## What you can do with it

- **Record the automations you already have.** Choose your app's root folder and TapCap automatically finds the
  Maestro flows, iOS UI tests and Android UI tests in it. Your app and your automations stay as they are.
- **Record on iOS and Android.** TapCap works with iOS simulators and Android emulators.
- **Watch it happen.** The simulator or emulator is shown live in TapCap's window while it records.
- **Design your touches.** Combine a style with as many lighting effects as you like and a distortion that bends the
  app itself, then fine-tune every setting. The style is saved with your project, so all your videos match.
- **Change your mind later.** Pick a different style, preview it on a recording you already have, and render it
  again. You don't have to run the automation again.
- **Edit it your way.** You get a finished video, and also the touches by themselves on a transparent background
  to layer over the recording in Final Cut Pro, Premiere or DaVinci Resolve.
- **Get the sizes you need.** TapCap can also make every recording as a square video, a 16:9 video and, for iOS, an
  App Store preview.
- **Clean up the status bar.** TapCap can set the time, battery and signal to what you see in Apple's own
  screenshots.
- **Script it.** The TapCap CLI records and renders from Terminal with the same project and style as the app.
- **Record by hand.** If you don't have an automation for something, use the app yourself while TapCap records
  your touches.

## What you can record

| | iOS simulator | Android emulator |
|---|---|---|
| Maestro flows | Yes | Yes |
| UI tests | XCUITest | Espresso and UI Automator |
| By hand | Yes | Yes |

Espresso and UI Automator need an emulator with a Google APIs system image. Tests written with Jetpack Compose's
own test tools can't be recorded, but Compose apps can.
[Help](https://adeptusastartes.github.io/TapCap/help.html#compose) explains why and what to use instead.

## Get started

1. Start a simulator or emulator.
2. In TapCap, choose File ▸ New Project… and select your app's root folder.
3. Click a flow or test in the sidebar, then click Record Take.

When it's done, the video opens in TapCap. Right-click it in the sidebar and choose Show in Finder to get the
files. [Get Started](https://adeptusastartes.github.io/TapCap/getting-started.html) goes through it in detail.

You can do the same from Terminal:

```bash
tapcap take path/to/flow.yaml
```

## Install

TapCap needs a Mac with Apple silicon and macOS 26 or later. You'll also need Xcode to record iOS simulators,
Android Studio to record Android emulators, and Maestro to record Maestro flows.

There's no release yet. The first one will be available through Homebrew and as a disk image on the
[Releases](https://github.com/AdeptusAstartes/TapCap/releases) page. Until then, you can
[build it from source](#build-from-source).
<!-- Homebrew: the cask command goes here once it's published. -->

## Docs

- [Get Started](https://adeptusastartes.github.io/TapCap/getting-started.html): what you need, installing TapCap, and recording your app
- [Projects](https://adeptusastartes.github.io/TapCap/projects.html): what TapCap finds in your folder, and the project file
- [Recording](https://adeptusastartes.github.io/TapCap/recording.html): choosing a device, recording a take, and the live view
- [Customizing](https://adeptusastartes.github.io/TapCap/customizing.html): color, presets, effects and Advanced
- [Outputs](https://adeptusastartes.github.io/TapCap/outputs.html): the three videos, App Store previews, square and 16:9
- [TapCap CLI](https://adeptusastartes.github.io/TapCap/command-line.html): every command, with examples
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

The TapCap CLI builds on its own with `swift build`, and runs with `swift run tapcap --help`.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for building, the tests, and pull requests.

## License

MIT. See [LICENSE](LICENSE).
