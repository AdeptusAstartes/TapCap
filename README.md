<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/Media/Logo/readme-dark.png, docs/Media/Logo/readme-dark@2x.png 2x">
    <img src="docs/Media/Logo/readme-light.png" srcset="docs/Media/Logo/readme-light@2x.png 2x" width="600" alt="TapCap">
  </picture>
</h1>

**[Read the docs](https://adeptusastartes.github.io/TapCap/)** · [Get Started](https://adeptusastartes.github.io/TapCap/getting-started.html) · [Install](#install) · [tapcap.dev](https://tapcap.dev)

[![Tests](https://github.com/AdeptusAstartes/TapCap/actions/workflows/tests.yml/badge.svg)](https://github.com/AdeptusAstartes/TapCap/actions/workflows/tests.yml)
[![Latest release](https://img.shields.io/github/v/release/AdeptusAstartes/TapCap)](https://github.com/AdeptusAstartes/TapCap/releases/latest)
[![License: MIT](https://img.shields.io/github/license/AdeptusAstartes/TapCap)](LICENSE)
[![macOS 26 or later](https://img.shields.io/badge/macOS-26%2B-blue)](#install)
[![Listed on mcpservers.org](https://mcpservers.org/badge.svg)](https://mcpservers.org/servers/adeptusastartes/tapcap)
[![Vibe coded by a real developer](https://img.shields.io/badge/vibe_coded-by_a_real_developer-brightgreen)](#how-tapcap-was-made)

<table>
<tr>
<td align="center" width="2000">
<h3>Vibe-coded with ❤️ by Claude Code, and a professional software developer</h3>
Claude wrote every line of code. I fussed over every detail.<br><br>
<b><a href="#how-tapcap-was-made">Here's how it was made.</a></b><br><br>
</td>
</tr>
</table>

**TapCap turns UI automations into App Store previews, product demos, and other videos of your app, with every touch
drawn in. Start with one of the great-looking presets, then adjust its color, size, timing, and effects until it's
just right.**

https://github.com/user-attachments/assets/b9860ca7-bcb6-4fee-a1d3-87ee2dad6f19

Recording an app by hand is a performance. Every tap and swipe has to be timed just right, and if you fumble one,
you start over. With TapCap, a UI automation does the performing. You decide what happens, and it plays out the
same way in every take.

**Write it once, and record it for every release.** The automation stays in your project. When a new version of your
app is ready, run it again, or change it first if something moved, and you have a new video.

It works for other languages too. Set your app to another language, record the same automation, and that App Store
listing gets a preview of its own.

A UI automation is anything that drives your app for you, whether that's a Maestro flow, an XCUITest, or an
Espresso or UI Automator test. It doesn't have to test anything. If you've never made one, an AI agent can write
you a Maestro flow in minutes.

*What a recording of an automation doesn't show is the touches.* Buttons press themselves and lists scroll on their
own. TapCap draws every tap, swipe, and long press, in the right place at the right moment.

And they can look like almost anything. Start with one of the built-in styles and presets, from a clean ring to a ring
of fire. Light it up with neon, plasma, or a shower of sparks. Send a ripple through your app as if the screen were
water, or put a glass lens under the finger that magnifies what it touches. Then make it your own: the color, size,
timing, trails, and glow can all be adjusted, and you see each change as you make it.

That control is why TapCap exists. Other tools can show you where a touch happened, but they don't give you nearly
enough say in what it looks like.

<!-- Video: the same few seconds of an app, without touches and then with them. -->

## Styles and effects

<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ring-filled-burst"><img src="docs/Media/Styles/ring-filled-burst.png" width="160"></a><br>Ring</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#disc-spotlight"><img src="docs/Media/Styles/disc-spotlight.png" width="160"></a><br>Disc</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#fire-collide"><img src="docs/Media/Styles/fire-collide.png" width="160"></a><br>Fire</td></tr></table>

<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#neon-ring-filled-burst"><img src="docs/Media/Effects/neon-ring-filled-burst.png" width="160"></a><br>Neon</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#plasma-ring-filled-burst"><img src="docs/Media/Effects/plasma-ring-filled-burst.png" width="160"></a><br>Plasma</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#sparks-ring-filled-burst"><img src="docs/Media/Effects/sparks-ring-filled-burst.png" width="160"></a><br>Sparks</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#glass-ring-filled-burst"><img src="docs/Media/Effects/glass-ring-filled-burst.png" width="160"></a><br>Glass</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ripple-ring-filled-burst"><img src="docs/Media/Effects/ripple-ring-filled-burst.png" width="160"></a><br>Ripple</td></tr></table>

See [Styles](https://adeptusastartes.github.io/TapCap/styles.html) in the docs for examples of every style, preset, and effect.

## What you can do with it

- **Record the automations you already have.** Choose your app's root folder and TapCap automatically finds the
  Maestro flows, iOS UI tests, and Android UI tests in it. Your app and your automations stay as they are.
- **Or record by hand.** Use your app in the simulator or emulator yourself while TapCap records your touches. You get
  the same styles, effects, and settings as you do with an automation, and you can change the look afterward.
- **Record on iOS and Android.** TapCap works with iOS simulators and Android emulators.
- **Watch it happen.** The simulator or emulator is shown live in TapCap's window while it records.
- **Design your touches.** Mix and match as many lighting effects as you like on a style, and add one distortion effect
  that bends the app itself. Then fine-tune every setting. The style is saved with your project, so all your videos
  match.
- **Change your mind later.** Pick a different style, preview it on a recording you already have, and render it
  again. You don't have to run the automation again.
- **Edit it your way.** You get a finished video, and also the touches by themselves on a transparent background
  to layer over the recording in Final Cut Pro, Premiere, or DaVinci Resolve. TapCap isn't a video editor, so that's
  where to add title cards, labels, and music.
- **Get the sizes you need.** TapCap can also make every recording as a square video, a 16:9 video and, for iOS, an
  App Store preview.
- **Clean up the status bar.** TapCap can set the time, battery, and signal to what you see in Apple's own
  screenshots.
- **Script it.** The TapCap CLI records and renders from Terminal with the same project and style as the app.

## What you can record

| | iOS simulator | Android emulator |
|---|---|---|
| Maestro flows | Yes | Yes |
| UI tests | XCUITest | Espresso and UI Automator |
| By hand | Yes | Yes |

Espresso and UI Automator need an emulator with a Google APIs system image. Tests written with Jetpack Compose's
own test tools can't be recorded, but Compose apps can.
[Help](https://adeptusastartes.github.io/TapCap/help.html#compose) explains why and what to use instead.

## Install

TapCap needs a Mac with Apple silicon and macOS 26 or later. You'll also need Xcode to record iOS simulators,
Android Studio to record Android emulators, and Maestro to record Maestro flows.

Install it with Homebrew:

```bash
brew install --cask adeptusastartes/apps/tapcap
```

TapCap comes from my own Homebrew tap, and Homebrew asks you to trust a tap like that before it installs anything
from it. Using the full name, as above, trusts TapCap and nothing else.
[Get Started](https://adeptusastartes.github.io/TapCap/getting-started.html#install) has more about that.

Or download TapCap from the [Releases](https://github.com/AdeptusAstartes/TapCap/releases/latest) page. Either way,
TapCap tells you when there's a new version and can install it for you. You can also
[build it from source](#build-from-source).

## Get started

1. **Create a project.** Choose File ▸ New Project… and select your app's root folder. TapCap automatically finds
   your Maestro flows, iOS UI tests, and Android UI tests.
2. **Start a simulator or emulator.** For a Maestro flow, make sure your app is installed on it.
3. **Record.** Click a flow or test in the sidebar, then click Record Take. To see how it will look
   first, click Preview Take, which runs it with its touches drawn in but doesn't record anything.

When it's done, the video opens in TapCap. Right-click it in the sidebar and choose Show in Finder to get the
files. [Get Started](https://adeptusastartes.github.io/TapCap/getting-started.html) goes through it in detail.

You can do the same from Terminal:

```bash
tapcap take path/to/flow.yaml
```

## Docs

**The docs are at [adeptusastartes.github.io/TapCap](https://adeptusastartes.github.io/TapCap/).** They cover everything, from
installing TapCap to what to do when a take fails.

- [Get Started](https://adeptusastartes.github.io/TapCap/getting-started.html): what you need, installing TapCap, and recording your app
- [App Store Previews](https://adeptusastartes.github.io/TapCap/app-store-previews.html): making one, from planning it to uploading it
- [Projects](https://adeptusastartes.github.io/TapCap/projects.html): what TapCap finds in your folder, and the project file
- [The Interface](https://adeptusastartes.github.io/TapCap/interface.html): the window, the live view, your takes, and Settings
- [Recording](https://adeptusastartes.github.io/TapCap/recording.html): what you can record, recording a take, and recording by hand
- [Customizing](https://adeptusastartes.github.io/TapCap/customizing.html): color, presets, effects, and Advanced
- [Outputs](https://adeptusastartes.github.io/TapCap/outputs.html): the three videos, App Store previews, square, and 16:9
- [AI Agents](https://adeptusastartes.github.io/TapCap/ai-agents.html): let Claude, ChatGPT, or Codex make the video for you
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

## How TapCap was made

Claude wrote every line of code in TapCap. I've been a professional software developer for about 30 years, and I
fussed over every detail. I designed the features, planned the architecture, set the coding rules, and oversaw the
code before, during, and after it was written. Claude did the visual design as well, and I was just as picky about
that.

A lot of vibe-coded software is slop, and I didn't want TapCap to be. Here are some of the details I cared about.

**In the app:**

- Save a look you like as your own preset. Export your presets so you never lose them, and import them on another
  Mac.
- Try a new look on a take you've already recorded, and see it play before you render anything.
- Anything you've changed since the take was rendered is marked, and you can put it back one setting at a time or
  all at once. Undo works too.
- Every advanced touch style setting has a **?** button that says what it does.
- An AI agent can use TapCap too. It comes with an MCP server, so you can ask Claude, ChatGPT, or Codex for an App
  Store preview and get one. See [AI Agents](https://adeptusastartes.github.io/TapCap/ai-agents.html).
- Each effect is only offered on the styles it suits.
- UI tests are built before recording starts, so you don't have to cut the wait out of your video.
- The status bar can show 9:41 with full battery and signal, and your simulator's own comes back afterward.
- An App Store preview comes out at a size Apple accepts, with the silent audio track App Store Connect wants.
  TapCap warns you if it's too short or too long.

**And around it:**

- It's extensively documented, with step-by-step guides and examples. I know how to use TapCap because I built it,
  but I'm not leaving you to figure it out on your own.
- Every style, preset, and effect has a clip in the docs, so you can see what it looks like before you try it.
- You can install it with Homebrew or download it yourself, and updates are built in.
- Tests run on every pull request, and a separate set records real takes on a simulator and an emulator and checks
  every touch.
- The architecture and coding rules are written down in [AGENTS.md](AGENTS.md), and all of the code has to follow
  them.
- The main parts of the code each have their own README, sitting right next to the code, that explains how that part
  works and why. AGENTS.md tells the agent to read it before it touches anything there, so it only loads the rules for
  the code it's working on, and doesn't have to guess at the pattern from whatever file it opened first. It's the same
  kind of README I'd want a new developer to read on their first day.
  [Here's the one for touches](Sources/TapCapCore/Touches/README.md).
- It has a logo and an icon that got as much attention as everything else.

## Support TapCap

If TapCap helped you make your App Store preview, I'd love to hear about it. Donations are welcome too.

<a href="https://buymeacoffee.com/nativitymobile"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" width="270" alt="Buy me a coffee"></a>

## Contributing

This app is built to be extended. If there's a bug you find that you can fix or a feature you want, add it and put up a pull request.
That goes for anything in TapCap. A new preset is the easiest place to start. Each one is a single Swift file with
everything about it, so you can copy the closest one and change it.

[CONTRIBUTING.md](CONTRIBUTING.md) has the steps for adding a preset, style, or effect, along with building, the tests, and
pull requests.

## License

MIT. See [LICENSE](LICENSE).
