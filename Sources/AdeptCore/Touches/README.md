# Touches

Everything that answers "where and when was the screen touched?" lives here. Drawing the touches is a
different job (see `Drawing/`).

The thing to understand first: **nobody hands Adept the touches.** Maestro and XCUITest inject theirs
inside the simulator, where screen recorders can't see them, and a person's mouse clicks are
translated on the way in. What all of them leave behind is log lines, so Adept reads logs. None of
those logs is an API: Apple and Maestro can reword them in any release. That one fact shapes the
whole folder.

## From a log line to a touch

```
 log line ──► parser ──► FingerSample ──► FingerTracker ──► Touch
              (RecapLog,   one finger,      samples of one     tap, long press or swipe,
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
| Maestro's driver log (a file) | `DriverLog` | Maestro's taps, long presses and swipes | The path a swipe really took |

No single log is enough, so each **touch source** picks its own:

- `RecapTouchSource`, for tests: the recap log, with the other fingers from XCTest's steps.
- `BackBoardTouchSource`, for touches made by hand. It would see a test's touches too, so it's only
  used when nothing else is touching the screen.
- `MaestroLogSource`: Maestro's driver log.
- `FallbackTouchSource`: one source with another behind it. Maestro takes use the recap log, backed by
  the driver log, so an Xcode that rewords its log makes a take less exact instead of empty.

## Time

Touches have to line up with a video, so every parser reports wall-clock times, and time 0 is the
moment `simctl` said recording began. The recap log's and backboardd's lines are Debug level, which
the simulator never stores. They have to be streamed while the take runs (`LogStream`), starting half
a second early because a new stream misses its first moments. That's also why a take saves its touches:
they can't be read again.

## When the wording changes

1. The parser for that log is the only code that knows its wording. Fix it there.
2. Add the new lines to `Tests/AdeptCoreTests/Fixtures/`, as they were really logged, with app names
   and bundle IDs replaced by placeholders.
3. Keep reading the old wording: people are on different versions of Xcode.

A take whose test ran but has no touches warns, with the versions involved. Silence would look like
Adept drew nothing for no reason.
