# Runners

A runner is what makes things happen on screen during a take: Maestro, XCUITest, or nobody (a person
using the Simulator). Each is one file conforming to `TestRunner`, and `TapCapFile.runner` picks it.

The thing to understand first: **a runner doesn't record, draw, or read touches.** It answers questions
and does its part when `TakeSession` asks (see `Takes/README.md`): is the test there, would anything
make it fail, build it, start it, clean up. That's what lets one take sequence serve all three. Where
the touches come from is the device's answer, since it depends on both (see `Devices/README.md`).

| | `MaestroRunner` | `XCUITestRunner` | `ManualRunner` |
|---|---|---|---|
| Runs on | iOS, Android | iOS | iOS, Android |
| Runs | `maestro test` | `xcodebuild test-without-building` | nothing: records until stopped |
| Builds first | no | yes | no |
| Touches from (on iOS) | backboardd, backed by Maestro's driver log | the recap log | backboardd |
| Left behind | a driver that breaks the next take | nothing | nothing |

## Leftovers

Maestro's iOS driver keeps running after `maestro test` exits. The next run can't reach it, tries to
start another, and fails two minutes later with "iOS driver not ready in time". So:

- `cleanUp` stops the driver the take started.
- `leftoverProblem` finds one that was already there (from Maestro Studio, its MCP, or an earlier run).
  TapCap explains and **asks** before stopping it, since it may be someone's open session.

Drivers are found by the simulator's UDID, so one on another simulator is left alone.

## Flows that move the finger themselves

Maestro's swipes are one straight move, and the screen coasts after them. A flow's scripts can do better by moving the
finger one position at a time, through the web server that `maestro mcp` has for its viewer. `MaestroRunner` looks for
`TAPCAP_TOUCH_PORT` in the flow and everything it runs, and only then starts that server (`MaestroTouchServer`), gives the
flow its port, and stops it when the flow ends. It never makes a touch of its own.

`TestBed/maestro/scripted/` has an example. `FingerScriptGuide` gives AI agents the same script, and a test checks that they match.

## Adding a runner

1. One file conforming to `TestRunner`. If it's a single command, `ProcessTestRun` runs it.
2. A case in `RunnerKind` with the platforms it can record on, the settings it needs in
   `TapCapSettings`, and its checks in `TapCapFile.validate`.
3. Its touch source on each kind of device, in that device's `makeTouchSource(for:)`.
