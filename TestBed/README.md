# Test bed

Two small apps, one for iOS and one for Android, that TapCap is tested against. They also supply the screenshots and videos for the README and docs. They aren't examples for users.

Both apps are called Gestures and have the same five tabs, one per gesture TapCap draws. Each gesture gets a visible reaction, so a drawn touch can be checked against what the app did:

| Tab | Gesture | Reaction |
|---|---|---|
| Tap | tap the heart | it shrinks while held, bounces, and the like count goes up |
| Swipe | swipe the list | 30 color swatches scroll |
| Drag | drag the card | it follows the finger and stays where it's dropped; its offset is shown |
| Hold | long-press the pin | a ring fills over 0.8 s, then it pins (or unpins) |
| Zoom | pinch the picture | it zooms, from 1× to 4×, with the level shown |

Every screen also works in landscape.

The apps always start dark, whatever the simulator or emulator is set to, because TapCap starts them and can't choose its appearance. The sun button at the top right switches to light until the app restarts.

The iOS app takes one launch argument, `-websiteTitles YES`, used only for recording the website's videos. The Zoom
screen then says "Tap the picture" and "Watch what it does."

In debug builds, both apps also log every touch they receive (see [Ground truth](#ground-truth)).

Both apps use the app ID `com.example.gestures` and the same element IDs (`likeButton`, `swatchList`, `dragCard`, `holdButton`, `zoomPicture`, …), so one Maestro flow drives both.

## The journey

The same steps, in the same order, in all three tests:

1. **Tap:** like three times.
2. **Swipe:** swipe the list up twice, then down once.
3. **Drag:** drag the card up.
4. **Hold:** hold the pin until it pins.
5. **Zoom:** pinch out.
6. **Landscape:** rotate left, pinch back in, like twice on Tap, and swipe the list up once on Swipe.
7. **Portrait:** rotate back.

Maestro has no pinch or multi-touch command, so `maestro/journey.yaml` skips the two pinches. Its drag also goes further: Maestro swipes from the card to near the top of the screen, while the native tests drag it 180 points (dp on Android).

## Running

**iOS** (`ios/Gestures.xcodeproj`, a SwiftUI app with an XCUITest target). Beside the project is a workspace,
`ios/Gestures.xcworkspace`, as CocoaPods makes, so TapCap lists the workspace. There are two schemes: `Gestures`
runs `JourneyUITests` and `LikeUITests`, `Like` only `LikeUITests`, and `Like Fails` only `FailingUITests`, which fails
on purpose for TapCap's test of a failed take.

```bash
xcodebuild -project ios/Gestures.xcodeproj -scheme Gestures -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
```

**Android** (`android/`, a Kotlin and Jetpack Compose app with a UiAutomator test):

```bash
cd android
./gradlew connectedDebugAndroidTest
```

The test uses UiAutomator rather than Compose's own testing APIs. UiAutomator's touches go through the system's input dispatcher, like a real finger's and like Maestro's, so touch sources outside the app can see them. Compose's testing APIs deliver touches straight to the app's views, where nothing else can see them.

Two more tests show how the other common libraries behave:

- **`EspressoTest`:** a tap, a long press, and a swipe. Espresso's touches go through the input dispatcher too, so TapCap sees them.
- **`FailingTest`:** fails on purpose, after two taps, for TapCap's test of a failed take. Running all of the app's
  tests runs it too, and it fails.
- **`ComposeJourneyTest`:** the portrait half of the journey with Compose's testing APIs. Nothing outside the app sees its touches. It also isn't worth recording: those APIs run the app on a simulated clock, so 5.3 seconds of gestures play in about one, and a 1.5-second drag is over in a frame or two.

Projects that are organized in other ways are in `TestProjects/`.

**Maestro** (either platform, with the app installed):

```bash
maestro test maestro/journey.yaml
```

The folder is laid out like a real project's, to check how TapCap lists flows:

| File | In TapCap's list |
|---|---|
| `journey.yaml`, `like.yaml`, `scroll.yaml` | At the top: Maestro runs these itself when it's given the folder |
| `subflows/start.yaml`, a helper the two short flows use | Underneath, in its folder |
| `failing/likes-three.yaml`, which fails on purpose: TapCap's test of a failed take uses it | Underneath, in its folder |
| `scripted/scripted-touches.yaml`, whose script, `touches.js`, moves the finger itself: exact scrolls, a tap, a swipe, and a pinch. iOS only. TapCap's guide for AI agents gives them the same script | Underneath, in its folder |
| `config.yaml` | Not listed: it's Maestro's settings, not a flow |

## Checking the app opens them right

The Mac app's fast tests (`AppTests/TestBedListTests.swift`) open this test bed, its folders, and `TestProjects/`
every way a person can, and check the app finds what's here, in the form the left panel shows it.
Adding something here is fine. If you rename or remove something those tests list, change them with it.

```bash
xcodebuild -project TapCap.xcodeproj -scheme TapCap test -only-testing:TapCapTests     # seconds; no window
xcodebuild -project TapCap.xcodeproj -scheme TapCap test -only-testing:TapCapUITests   # about two minutes; uses the mouse
```

The UI tests only check the window is wired up: they open TestBed through the menu, record one take, and move
the takes. Both run the app on a home folder of its own, so they never see your projects, settings, or takes.

## Checking TapCap against the apps

`Scripts/test-takes.sh`, at the top of the repository, records real takes of these apps with TapCap, and checks
each one against what the app says it was touched with (below):

- **Every touch is there,** with none extra, of the right kind, within 5 pixels and 60 ms of where and when the
  app got it.
- **Something is drawn** where each touch is, in the take's overlay.
- **The recording is the device's full size.**
- **The recording starts with the app open,** not with the home screen or the app's launch screen. Takes by hand
  aren't checked for this: they start wherever the person started them.

| Platform | Takes |
|---|---|
| iOS | Maestro, XCUITest, and by hand |
| Android | Maestro, UI Automator, Espresso, and by hand |

Nobody has to touch anything. On Android, clicks are sent through the emulator's console, which arrive the way a
person's do. On iOS, a take by hand reads every touch iOS handles, so a Maestro flow makes them.

It needs a booted simulator and a running emulator (with a Google APIs image), and takes about three minutes,
because iOS and Android run at the same time. It builds and installs the apps first. A plain `swift test`
skips all of this.

```bash
Scripts/test-takes.sh                          # everything
Scripts/test-takes.sh AndroidTakeTests         # only Android, or IOSTakeTests
Scripts/test-takes.sh IOSTakeTests/xcuitest    # one take
Scripts/test-takes.sh --simulator <UDID> --emulator <serial>   # with more than one running
```

The takes are kept in `.build/TakeTests` until the next run, and a failure says which take and touch to look at.

## Ground truth

Debug builds log every touch the app itself receives, so a touch source's positions and times can be checked against what really happened. Both apps use the same `key=value` line, one per finger per change:

```
touch phase=began id=1 x=220.0 y=504.0 portraitX=220.0 portraitY=504.0 uptime=223751.859793 wall=1797470814.531368 orientation=portrait
touch phase=down id=0 x=640.0 y=1476.0 uptime=2654.017000 wall=1797470902.375000 rotation=0
```

| | iOS | Android |
|---|---|---|
| Where | Unified log, subsystem `com.example.gestures`, category `Touches`. A gesture recognizer on the window sees every touch without blocking any. | Logcat, tag `TouchLog`, from `MainActivity.dispatchTouchEvent`. Batched moves are logged from their historical samples. |
| Read with | `xcrun simctl spawn <udid> log stream --level debug --predicate 'subsystem == "com.example.gestures"'` | `adb logcat -v epoch -s TouchLog` |
| Phases | `began`, `moved`, `ended`, `cancelled` | `down`, `move`, `up`, `cancel` |
| `id` | A number per finger, from 1, counting up for the app's life | MotionEvent's pointer ID (0, 1, …) |
| `x`, `y` | Window points, which turn with the interface in landscape | Display pixels as the screen is currently turned (`getRawX`/`getRawY`) |
| Portrait position | `portraitX`, `portraitY`: the screen's fixed portrait points | Not logged; use `rotation` |
| `uptime` | `UITouch.timestamp`, in seconds since boot | Event time on the `uptimeMillis` clock, in seconds (millisecond precision) |
| `wall` | The same moment on the device's wall clock. The simulator shares the Mac's clock. | The same moment on the device's wall clock. The emulator's clock drifts from the Mac's, by −120 ms to −11 s so far (it stops while the Mac sleeps). |
| Orientation | `orientation=portrait`, `landscapeLeft`, … (the interface's). `XCUIDevice` `.landscapeLeft` gives `landscapeRight`. | `rotation=0`, `90`, … (the display's, in degrees) |
