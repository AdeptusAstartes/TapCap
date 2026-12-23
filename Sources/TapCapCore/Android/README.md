# Android

Recording takes on Android emulators: finding them, streaming the screen, and reading the touches.
`EmulatorDevice` is where it all meets the rest of TapCap (see `Devices/`).

The thing to understand first: **the screen and the touches are timed by different clocks.** The screen
stream uses the Mac's, and Android times touches by how long the emulator has been running. Everything
is on the Mac's clock before it leaves this folder.

## The screen

Every emulator runs a gRPC server that sends its screen at full size, an image each time it changes.
`EmulatorScreenStream` reads it, and both `EmulatorRecording` and `EmulatorLiveScreen` are built on it.

- **Why not `adb shell screenrecord`?** It can't record more than 2560 pixels high, which is less than
  many phones have, and it only says roughly when it started.
- **When the server is missing:** an emulator started with `-port` and without `-grpc` doesn't have it.
  It can't be recorded, and TapCap says why.
- **Frame rate** depends on the emulator's graphics. The same test recorded at 60 frames a second with
  hardware graphics and about 30 with software.
- **Frames are stored upright.** When a test or an app turns the screen, the images don't turn. When a
  person turns the emulator itself they do, and `EmulatorImage` turns them back.

## The touches

| Source | Parser | What's in it | What isn't |
|---|---|---|---|
| Perfetto's input trace | `PerfettoTrace` | Every touch Android handles, every finger | Anything live: it can be 5 s late. Anything at all on Google Play images |
| Maestro's log | `MaestroAndroidLog` | Maestro's touches, as they happen | The path a swipe really took |
| `getevent` | `GetEventLog` | Touches made by hand, live, every finger | Any test's touches |

- **Maestro** takes show Maestro's log live and keep Perfetto's touches, or the log's on an emulator
  without the trace (`MaestroAndroidTouchSource`).
- **UI Automator and Espresso** takes use Perfetto alone, so nothing is shown live and a Google Play image
  can't be used (`PerfettoTouchSource`).
- **Takes made by hand** use `getevent` (`GetEventTouchSource`).

Perfetto and `getevent` describe the upright screen, like the video. Maestro's log describes the screen
as it's turned, so `ScreenRotation` converts it.

Maestro's log leaves out where most swipes end, so `MaestroAndroidLog` works that out the way Maestro's
own code does. A Maestro that changes how far it swipes would make those touches wrong, not missing.

## Native tests

`InstrumentedTestRunner` does what Android Studio's run button does: the project's own Gradle builds and
installs the app and its tests, then `am instrument` runs the one that was chosen. Its source code is only read.

- **Finding tests** (`Projects/`) only reads the project's files, following the Android standard: JUnit 4
  functions marked `@Test`, in a module's `src/androidTest` or `src/androidTest<Variant>` folder. Tree-sitter
  reads the Kotlin and Java, so nothing is built. Inherited tests are found if the parent class is in the
  module. Suites, and classes whose tests come from a library, are listed as a whole.
- **Only Gradle knows the variants,** and asking it runs the project's own code. So TapCap doesn't until it's
  needed: opening a folder someone downloaded never runs any of it.
- **All device tests are listed,** not only UI tests, because Android doesn't tell them apart.
- **A library has no app to install;** its tests run in an app of their own.
- **A test that runs with several values is several tests to Android** ("adds[0]", "adds[1]"), so a test is
  chosen by a pattern, not by its plain name, which would match none of them.
- **`am instrument` always exits with 0,** even when tests fail or the test doesn't exist. Only "OK (1 test)"
  in what it prints counts as a pass.
- **Gradle installs on every connected device** unless `ANDROID_SERIAL` names one, so it always does.

## Why Compose tests aren't supported

Apps built with Compose are fine. Tests written with Compose's own test tools can't be recorded usefully:

- **They run on a simulated clock.** The journey in `TestBed/` has 5.3 seconds of gestures, and as a Compose
  test it plays in about one.
- **Their touches never reach Android.** The test library calls the view's `dispatchTouchEvent` itself, so
  Perfetto, `getevent`, and even the app's activity don't see them.

Seeing those touches would mean adding code to people's tests, and TapCap never edits their source code. It
wouldn't fix the clock either. UI Automator and Espresso send real input in real time, so they work.

## Time

Android times touches by uptime, so `EmulatorClock` measures when uptime was 0, for every take. The
emulator's own wall clock is no use: it stops while the Mac sleeps, and was once 11 seconds behind.

## How exact it is

Compared with the touch log of the apps in `TestBed/` (Pixel 10 Pro, Android 17, December 2026):

| Source | Touches found | Position | Start time |
|---|---|---|---|
| Perfetto | 62 of 62 | within 1.2 pixels | exact |
| Maestro's log | 41 of 41 | exact | 28 ms early to 6 ms late |
| `getevent` | 8 of 8 | within 0.1 pixels | within 1 ms |

Those are the parsers alone. Matching the clocks adds about 1 ms. In a recording, the app visibly reacts
20 to 31 ms after each tap.

### How well it finds tests

The same reading of 284 test files, from `TestBed/` and five public projects (DuckDuckGo, Signal, Wikipedia,
Now in Android, and Google's testing samples), found all 1,072 tests marked `@Test`, each in its class
(December 2026).

## What hasn't been tried

- **A whole take on a Google Play image.** Its touches would come only from Maestro's log.
- **Older versions of Gradle and the Android plugin.** Only Gradle 9.6 with version 9.5 of the plugin has
  been run.
- **A module that isn't where its name says.** ":feature:login" is expected in `feature/login`, which a
  project can change. Gradle then says there's no such module.
- **Modules with nothing but tests** (the `com.android.test` plugin) aren't supported: their tests are in
  `src/main`. Neither is JUnit 5, which needs an add-on on Android.
- **Foldables, tablets, and emulators with more than one display.** Only the main display is read.
- **An app that turns the screen itself during a Maestro take.** Maestro logs only the turns it makes, so
  the touches shown live (and kept, on a Google Play image) would be in the wrong place.
