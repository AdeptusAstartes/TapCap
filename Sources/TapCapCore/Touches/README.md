# Touches

Everything that answers "where and when was the screen touched?" lives here. Drawing the touches is a
different job (see `Drawing/`).

The thing to understand first: **nobody hands TapCap the touches.** Maestro and XCUITest inject theirs
inside the simulator, where screen recorders can't see them, and a person's mouse clicks are
translated on the way in. What all of them leave behind is log lines, so TapCap reads logs. None of
those logs is an API: Apple and Maestro can reword them in any release. That one fact shapes the
whole folder.

## From a log line to a touch

```
 log line ──► parser ──► FingerSample ──► FingerTracker ──► Touch
              (RecapLog,   one finger,      samples of one     tap, long press, or swipe,
               BackBoardLog) one moment     finger, joined     in video pixels and seconds
```

`FingerTracker` decides what a touch was: a finger that moved 10 screen points is a swipe, one held
0.4 s is a long press, anything else is a tap. Each touch gets an ID when the finger lands and is
reported again as it grows, so a long swipe can be drawn live while it's still happening.

## Which log, and why

| Log | Parser | What's in it | What isn't |
|---|---|---|---|
| Recap (`com.apple.recap`) | `RecapLog` | Every touch a test makes, about every 16 ms | Any finger but the first; mouse clicks |
| XCTest's gesture steps (`com.apple.dt.xctest`) | `XCTestActionLog` | Every finger of a multi-finger gesture | Swipes |
| backboardd (`com.apple.BackBoard`) | `BackBoardLog` | Every touch iOS handles, every finger | Who made it |
| Maestro's driver log (a file) | `DriverLog` | Maestro's taps, long presses, and swipes | The path a swipe really took |

No single log is enough, so each **touch source** picks its own:

- `RecapTouchSource`, for tests: the recap log, with the other fingers from XCTest's steps.
- `BackBoardTouchSource`, for touches made by hand: every touch the simulator gets, whoever makes it.
- `MaestroLogSource`: Maestro's driver log.
- `FallbackTouchSource`, for Maestro's takes: backboardd's log, backed by the driver log, so an Xcode that rewords its log makes a take less exact instead of empty.
  It isn't the recap log because a flow's scripts can have other tools make touches, and only the ones made through XCTest are in
  that. The catch is that a click in the simulator during the take is drawn too.

There's nowhere better to look. The Mac's side of the simulator (Device Hub and CoreSimulator) logs no
positions at all, for tests or for mouse clicks.

## Position

**The logs describe the phone held upright, however it's turned.** So does the video: `simctl` records
the screen's upright pixels and, at most, marks the file as rotated. The two already agree, so landscape
needs no conversion, and adding one would put every touch in the wrong place.

The exception is Maestro's driver log. It logs taps upright like the rest, but swipes in the turned
screen's coordinates, so those do have to be turned back.

The logs also disagree on units (fractions of the screen, points, or pixels). Each parser's comments say
which it reads. By the time a position is in a `FingerSample`, it's in video pixels.

## Time

Touches have to line up with a video, so every parser reports wall-clock times, and time 0 is the
moment `simctl` said recording began. The recap log's and backboardd's lines are Debug level, which
the simulator never stores. They have to be streamed while the take runs (`LogStream`), starting half
a second early because a new stream misses its first moments. That's also why a take saves its touches:
they can't be read again.

## How exact it is

The apps in `TestBed/` log every touch they receive, so what a parser reports can be compared with what
really happened. The same journey, run by XCUITest and by Maestro in both portrait and landscape
(iOS 27.2, December 2026):

| Log | Touches found | Position | Start time |
|---|---|---|---|
| Recap (first fingers) | 36 of 36 | within 0.2 points | within 0.1 ms |
| XCTest's steps (a pinch's second finger) | 2 of 2 | within 0.2 points where it lands and lifts | up to 6 ms early |
| backboardd | 38 of 38 | exact | 0.4 ms late |
| Maestro's driver log (Maestro only) | 20 of 20 | exact | 5 to 18 ms early |

The second finger is the least exact because its path is worked out from the gesture's plan, not read.
In a fast pinch it was up to 12 points off along the way.

The driver log's swipes also finish early: Maestro logs 0.4 s for a swipe that really lasts 0.5 s.

When a parser changes, or a new iOS version comes out, compare again: touches that are a little late or
a little off are hard to see in a video. `TestBed/README.md` explains the apps' touch log.

## When the wording changes

1. The parser for that log is the only code that knows its wording. Fix it there.
2. Add the new lines to `Tests/TapCapCoreTests/Fixtures/`, as they were really logged, with app names
   and bundle IDs replaced by placeholders.
3. Keep reading the old wording: people are on different versions of Xcode.

A take whose test ran but has no touches warns, with the versions involved. Silence would look like
TapCap drew nothing for no reason.

## What hasn't been tried

- **Xcode 26 and earlier on a Mac without Xcode 27.** Installing Xcode 27 replaces the simulator system
  that every Xcode on the Mac uses, so older simulators were only tested running on the new one. There,
  iOS 26.5 logged test touches the same way, and backboardd's lines with slightly different wording.
- **A phone held upside down.**
