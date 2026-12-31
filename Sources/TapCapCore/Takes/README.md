# Takes

A take is one recording: a folder with `.take.json` (the touches made during it, what made them, and what
TapCap warned about), `output.log` (everything the test and its build printed, as they printed it), and its
videos. `Original` holds the recording and the two videos rendered from it, at the size they were recorded;
each output the project asks for (`Video/VideoOutput.swift`) adds a folder with the same three at its size,
(`Video/OutputWriter.swift`). Making a take and reading it back both live here.

The thing to understand first: **one moment ties everything together.** The recording and the touches
come from different programs that know nothing of each other. `recordingStart`, the wall-clock moment
`simctl` reported that recording began, is time 0 for both. Round it, or lose it, and every touch is
drawn at the wrong time. That's why takes save it to the millisecond.

## What happens during a take

`TakeSession.run` is the whole story, in order:

```
 check        the test exists; nothing left running would make it fail; versions are known
 build        UI tests only, before recording, so the build isn't in the video
 listen       the touch source starts first: a log stream misses its first moments
 start        a test that says when it begins (Maestro, XCUITest) starts here, and recording waits for
              that line, so the seconds its tool takes to start up aren't in the video
 record       simctl starts; this is recordingStart (other tests start after it)
 run          the test runs, its touches reported live
 stop         recording stops, the touches are read in full, the runner cleans up
 cut          the start of the recording, up to when the app is on screen
 save         .take.json, and output.log
 render       touch-overlay.mov and combined.mp4, then all three at each output's size
```

What runs the test (`Runners/`) and what it runs on (`Devices/`) are protocols, so this order is the
same for Maestro, XCUITest, and recording by hand, on any device.

**The app opening is cut, not waited for.** Most tests open the app first, so a recording starts with the
home screen and a launch screen. Recording only once the app was open would be a race: the test doesn't
wait for TapCap, so its first touch could be missed. Instead everything is recorded, and `RecordingStart`
cuts the start off `recording.mov` before anything is made from it. `recordingStart` moves by the same
amount, so nothing after that knows. The device says when the app replaced its launch screen (`appOpened`),
from its own log. What the test prints is no help: Maestro says it launched the app while the home screen
is still showing. If the log doesn't say, or something was touched first, nothing is cut. Nor is a take by
hand. The project's `startWhenAppIsOpen` turns it off.

**Stopping early** can happen at any step. The recording stops at once, not after the test has shut
down, and what was recorded is still saved and rendered. `simctl` must get SIGINT, once: any other
signal, or a second one, leaves a video that won't play.

**A preview is a take without the recording.** `TakeSession.preview` checks, builds, listens, and runs in the same
way, and reports the touches live, with `recordingStart` the moment the test began. It writes no files, so there's
nothing to delete afterward.

**A render can be stopped too,** and never costs a video. The videos are made in a temporary folder, and replace the
take's only once all of them are done. Stopped or failed, a render leaves the take as it was.

Stop works on a stuck render too. Reading a video's frames waits for macOS, and once, macOS never answered. Code that's
waiting like that can't notice it's been cancelled, so `TakeExporter` stops waiting for it instead.

A Maestro flow can say its touches are on a beat (see `Beat`). The take keeps it, so the project's `clickTrack` can put a
steady click in the combined video at any later render. The outputs for showing people stay silent.

## The parts

| File | What it does |
|---|---|
| `TakeSession.swift` | Makes a take. |
| `TakeEvent.swift` | What a take reports while it runs. |
| `Take.swift` | A take on disk: loading, saving, listing, moving to the Trash. |
| `TakeRecord.swift` | What's in `.take.json`. |
| `TakeVideo.swift` | A take's three videos and their file names. |
| `TakeRender.swift` | One render, which can be stopped from anywhere. |
| `TakeExporter.swift` | Renders the overlay and the combined video, then the outputs, at the end of a take or again later. |

## Where takes go

In the folder chosen for the project, each test has a folder of its own, named after its class and name
(or a flow's path in the project). A TapCap file for a single flow or test has its takes directly in its
folder. `TapCapFile.takesFolderURL` is the one place that decides this.

## Takes outlive the version that made them

People keep takes, so a newer TapCap must never lose one:

- `.take.json` has a format number. Older records are upgraded as they're read, and so are their folders:
  format 4 moved the videos into `Original`.
- The touches are saved in the take. Maestro deletes its logs after 14 days, and the simulator never
  keeps the ones TapCap streams.
- The settings saved with a take are only a record. If they can't be read any more, they're dropped
  and the take still loads.
- A folder that looks like a take but can't be read is listed with the reason, never hidden.

Rendering again uses the TapCap file as it is **now**, so changing a style and rendering an old take
redraws it in the new one.
