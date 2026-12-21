# TapCap

[![Tests](https://github.com/AdeptusAstartes/TapCap/actions/workflows/tests.yml/badge.svg)](https://github.com/AdeptusAstartes/TapCap/actions/workflows/tests.yml)

> [!NOTE]
> Vibe-coded with ❤️ by Claude Code. Guided every step of the way by an expert software developer.

TapCap records scripted tests on iOS simulators and Android emulators, and draws the touches.

## Styles

Every touch is drawn in one style, with a preset for its look. Each clip shows a tap, then a swipe, and a long press
where it looks different. They're on black here so they're easy to see; in a take they're drawn over your app, in the color you choose. They're only the presets as they come: every setting of every style and effect can be changed, under Advanced… in the style panel, or in the project file. Click one to play it on the [styles page](https://adeptusastartes.github.io/TapCap/styles.html).

### Ring

<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ring-filled"><img src="docs/Media/Styles/ring-filled.png" width="200"></a><br>Filled</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ring-subtle"><img src="docs/Media/Styles/ring-subtle.png" width="200"></a><br>Subtle</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ring-bold"><img src="docs/Media/Styles/ring-bold.png" width="200"></a><br>Bold</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ring-outline"><img src="docs/Media/Styles/ring-outline.png" width="200"></a><br>Outline</td></tr></table>

### Halo

<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#halo-soft"><img src="docs/Media/Styles/halo-soft.png" width="200"></a><br>Soft</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#halo-spotlight"><img src="docs/Media/Styles/halo-spotlight.png" width="200"></a><br>Spotlight</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#halo-rim"><img src="docs/Media/Styles/halo-rim.png" width="200"></a><br>Rim</td></tr></table>

### Sonar

<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#sonar-ping"><img src="docs/Media/Styles/sonar-ping.png" width="200"></a><br>Ping</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#sonar-radar"><img src="docs/Media/Styles/sonar-radar.png" width="200"></a><br>Radar</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#sonar-echo"><img src="docs/Media/Styles/sonar-echo.png" width="200"></a><br>Echo</td></tr></table>

### Ring Burst

<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ring-burst-pop"><img src="docs/Media/Styles/ring-burst-pop.png" width="200"></a><br>Pop</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ring-burst-shockwave"><img src="docs/Media/Styles/ring-burst-shockwave.png" width="200"></a><br>Shockwave</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ring-burst-snap"><img src="docs/Media/Styles/ring-burst-snap.png" width="200"></a><br>Snap</td></tr></table>

### Fire

<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#fire-collide"><img src="docs/Media/Styles/fire-collide.png" width="200"></a><br>Collide</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#fire-trace"><img src="docs/Media/Styles/fire-trace.png" width="200"></a><br>Trace</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#fire-blaze"><img src="docs/Media/Styles/fire-blaze.png" width="200"></a><br>Blaze</td></tr></table>

### Effects

Effects add to a style, each on the styles it suits. Lighting effects add light, any number at a time:

<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#neon-ring-filled"><img src="docs/Media/Effects/neon-ring-filled.png" width="200"></a><br>Neon (Ring, Filled)</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#plasma-ring-filled"><img src="docs/Media/Effects/plasma-ring-filled.png" width="200"></a><br>Plasma (Ring, Filled)</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#radiant-halo-soft"><img src="docs/Media/Effects/radiant-halo-soft.png" width="200"></a><br>Radiant (Halo, Soft)</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#prism-ring-filled"><img src="docs/Media/Effects/prism-ring-filled.png" width="200"></a><br>Prism (Ring, Filled)</td></tr></table>
<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#sparks-ring-filled"><img src="docs/Media/Effects/sparks-ring-filled.png" width="200"></a><br>Sparks (Ring, Filled)</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#charge-ring-filled"><img src="docs/Media/Effects/charge-ring-filled.png" width="200"></a><br>Charge (Ring, Filled)</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#glint-ring-filled"><img src="docs/Media/Effects/glint-ring-filled.png" width="200"></a><br>Glint (Ring, Filled)</td></tr></table>

Distortion effects bend the app's own pixels under the touch, one at a time:

<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#ripple-ring-filled"><img src="docs/Media/Effects/ripple-ring-filled.png" width="200"></a><br>Ripple (Ring, Filled)</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#glass-ring-filled"><img src="docs/Media/Effects/glass-ring-filled.png" width="200"></a><br>Glass (Ring, Filled)</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#dent-ring-filled"><img src="docs/Media/Effects/dent-ring-filled.png" width="200"></a><br>Dent (Ring, Filled)</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#shockwave-ring-filled"><img src="docs/Media/Effects/shockwave-ring-filled.png" width="200"></a><br>Shockwave (Ring, Filled)</td></tr></table>
<table><tr><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#smear-ring-filled"><img src="docs/Media/Effects/smear-ring-filled.png" width="200"></a><br>Smear (Ring, Filled)</td><td align="center"><a href="https://adeptusastartes.github.io/TapCap/styles.html#glitch-ring-filled"><img src="docs/Media/Effects/glitch-ring-filled.png" width="200"></a><br>Glitch (Ring, Filled)</td></tr></table>

## Making a project

File ▸ New Project… and choose the folder your app is in. TapCap looks there, and in the folders directly inside it, for:

| Looks for | What makes it one |
|---|---|
| **Maestro flows** | a `.yaml` or `.yml` file with an `appId:` or `url:` line above its steps |
| **iOS UI tests** | an `.xcodeproj` or `.xcworkspace` with a UI test target |
| **Android UI tests** | a Gradle project (`gradlew`) with a `src/androidTest` folder in one of its modules |

You can also choose an Xcode project or a single flow. TapCap asks which kind of test to use if there's more
than one, where the takes go and what each take makes. Last, it asks where to save the project file. It
starts beside what you chose, and you can save it anywhere: at the top of your repository, to share it with
your team, or outside it.

The project file is small: your style, your outputs and the test you picked. Commit it if you like. The takes
are large videos, so they go elsewhere, in `~/Movies/TapCap` unless you choose another folder. In the project
file, paths to things in its own folder, or below it, are relative, so a clone on another Mac works. Paths in
your home folder start with `~`, so they don't carry your user name.

File ▸ Project Settings… changes any of that later. File ▸ Open Project… opens a project again from its
project file, and Open Recent lists the last ones.

### Maestro flows

What the file or its folder is called doesn't matter. The line does:

```yaml
appId: com.example.app
---
- launchApp
- tapOn: "Sign in"
```

`appId` is the app Maestro opens, and a flow for a website has `url` instead. Maestro won't run a flow without
one of them, so yours already have it. TapCap only checks that the line is there, to tell flows from other YAML
files like `docker-compose.yml`. It doesn't matter which app it names.

At the top, TapCap lists the flows Maestro itself would run from that folder: the ones directly in it, or the
ones your `config.yaml` names under `flows:`. Flows in subfolders are below, by folder. Those are often helpers
for other flows, but you can record one by itself. Recording a flow runs only that flow, and the ones it calls.

### Android UI tests

TapCap records JUnit 4 tests, marked `@Test`, in a module's `src/androidTest` folder or the folder for one build
variant (`src/androidTestFree`). That's where Android Studio puts them.

## What can drive a recording

| | iOS simulator | Android emulator |
|---|---|---|
| Maestro | Yes | Yes |
| The platform's own UI tests | XCUITest | UI Automator and Espresso |
| You, by hand | Yes | Yes |

UI Automator and Espresso tests need an emulator with a **Google APIs** system image. A Google Play image doesn't
show their touches to anyone.

### Compose tests aren't supported

**Apps built with Jetpack Compose work.** Tests written with Compose's own test tools (`createComposeRule`,
`performClick`, `performTouchInput`) don't, for two reasons:

- **They don't run in real time.** Compose runs them on a simulated clock, as fast as it can. A 1.5-second
  drag is over in under a tenth of a second, so there's nothing to watch.
- **Their touches can't be seen.** They go straight to the app's view instead of through Android, so nothing
  outside the app knows about them.

To record a Compose app, write a separate script for the video:

- **Maestro:** a flow file. Nothing is added to your project.
- **UI Automator:** a test that can sit beside your Compose tests. To find elements by their `testTag`, set
  `testTagsAsResourceId` near the top of your UI:

  ```kotlin
  Modifier.semantics { testTagsAsResourceId = true }
  ```

TapCap never edits your source code to work around this.

## What a take makes

Every take makes three videos, at the size the simulator or emulator recorded, in the take's `Original` folder:

| File | What it is | What it's for |
|---|---|---|
| `recording.mov` | The simulator's or emulator's own recording, untouched. | The source. Edit it when you want the app on its own. |
| `touch-overlay.mov` | The touches alone, on a transparent background (ProRes 4444 with alpha). | A track above the recording in Final Cut Pro, Premiere, DaVinci Resolve or Matte, where you can move, retime, fade or recolor the touches. |
| `combined.mp4` | The two together. | Uploading or sharing as it is, without an editor. |

They're three files because people finish videos differently. Some upload `combined.mp4` straight away. Others
edit, and an editor needs the app and the touches apart: once touches are drawn into the picture, they can't be
moved, retimed or taken out. The touch layer lines up with the recording exactly, frame for frame.

### Outputs

Outputs, in the toolbar, also makes a take at other sizes. Each one checked gets a folder of its own, beside
`Original`, with the same three files at its size:

| Output | Folder | Size |
|---|---|---|
| App Store Preview | `App Store` | What App Store Connect accepts for the simulator's screen: 886×1920 from an iPhone with Face ID, 750×1334 from an iPhone SE, 1200×1600 from an iPad. Turned for landscape. iOS only. |
| Square | `Square` | 1080×1080 |
| 16:9 | `16x9` | 1920×1080 |

The screen is never stretched: it's scaled the same both ways and centered.

- **Square and 16:9 are letterboxed:** the whole screen, with the letterbox color around it, set under Outputs.
- **An App Store preview does what Apple's iMovie does with one.** An iPhone's screen is a little narrower than its
  preview's shape, so it's scaled to fill the frame and a few pixels come off the top and bottom. An iPad whose
  screen is a different shape from its preview (all but the 13-inch) would lose too much that way, so it's
  letterboxed.

The touch layer is placed the same way, with clear bars, so it still lines up over the recording.
The App Store's videos are H.264 at 30 frames a second with a silent stereo track, within
[App Store Connect's requirements](https://developer.apple.com/help/app-store-connect/reference/app-preview-specifications).
It takes previews from 15 to 30 seconds long, and TapCap says so when a take is outside that.

Outputs are saved with the project, so `tapcap take` makes the same ones. Re-render makes them again in the current
style. A folder from an output you've since unchecked is left where it is.

