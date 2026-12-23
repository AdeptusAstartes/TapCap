# Devices

What a take needs from the thing it records, whichever kind it is.

The thing to understand first: **`Device` is the only place iOS and Android differ.** `TakeSession`
starts a recording, runs a test, reads touches, and renders, and never asks which platform it's on. If
shared code ever needs `if platform == …`, something is missing from this protocol.

A device answers six questions:

| | iOS simulator (`Simulator/`) | Android emulator (`Android/`) |
|---|---|---|
| What's the screen's size and scale? | the device type's `capabilities.plist` | `adb shell wm` |
| How is it recorded? | `simctl io recordVideo` | the emulator's screen stream (gRPC) |
| How is it shown live? | CoreSimulator's framebuffer (`SimulatorScreen`) | the emulator's screen stream (gRPC) |
| Where are the touches? | the simulator's logs | the emulator's input logs and traces |
| Which tool does it depend on? | Xcode | the Android emulator |
| Is something running that would break a take? | another XCTest runner | no |

## Why the device picks the touch source

Which log has the touches depends on two things: what makes them (Maestro, a UI test, a person) and
what they're made on. The runner knows only the first. The device is told the runner and so knows both,
so `makeTouchSource(for:)` is here and each pairing is decided in one `switch`.

## Adding a kind of device

1. A type conforming to `Device`, in a folder of its own.
2. A `ScreenRecording`. Its `start()` has to return the moment of the first frame, to a frame or so:
   every touch is placed from it.
3. A `LiveScreen` for the app's live view, and a screenshot for when that can't connect.
4. A touch source for each runner it supports (see `Touches/README.md`).
5. Finding the ones that are running, in `DeviceManager`.
6. Optionally, overriding the status bar (`overrideStatusBar()` and `restoreStatusBar()`): a fixed time
   that suits the platform, full battery, and signal. Without them, the status bar shows as it is. Where the
   platform can tell (iOS can, Android can't), one someone has already overridden by hand is left alone.
