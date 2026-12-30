---
name: tapcap
description: Records iOS Simulator and Android emulator videos with every tap, swipe, long press, and pinch drawn in, using the tapcap command-line tool. Use when someone wants an App Store preview, a product demo, or any screen recording of their app that shows the touches, wants a Maestro flow, XCUITest, or Android UI test recorded as a video, or wants to restyle or re-render a TapCap take.
---

# TapCap

`tapcap` runs a test on a simulator or emulator, records it, and draws the test's touches on the video. The TapCap Mac app and `tapcap` share the same projects and takes.

## Before the first take

TapCap runs on a Mac with Apple silicon. In a cloud session, run these commands on the person's own Mac, not in the cloud machine: that's where the simulator is. If you can't reach it, say so and stop.

1. Find the tool: `tapcap --version`. If it isn't found, try `/Applications/TapCap.app/Contents/Helpers/tapcap`. If that's missing too, the person needs to install TapCap: https://github.com/AdeptusAstartes/TapCap
2. A simulator (`xcrun simctl list devices booted`) or an emulator (`adb devices`) has to be running already. TapCap doesn't start one.
3. For a Maestro flow, the app has to be installed on it already, and Maestro on the Mac. Xcode and Android tests are built and installed for you.

TapCap records what a test does. **Before you write or change a flow or test for a video, run `tapcap guide` and follow it.** It says what to ask the person, how to write a flow that's good to watch, and what to check. To record a flow or test as it is, you don't need it.

## Record a take

```bash
# A Maestro flow
tapcap take path/to/flow.yaml

# An XCUITest: a test, a class, or a whole target
tapcap take App.xcodeproj --scheme App --test AppUITests/PreviewTests/testPreview

# An Android UI test: a test or a class
tapcap take path/to/android-project --module :app --variant debug --test com.example.app.JourneyTest#journey

# The last one again
tapcap take
```

An Xcode workspace (`.xcworkspace`) works wherever a project does. To record a particular device, add `--device <id>` with the simulator's UDID or the emulator's serial number. `tapcap tests --scheme` takes it too.

**The first take makes a project file,** `<name>.tapcap`, beside the flow or Xcode project, or in the Android project's folder. That's often inside the person's repository. Tell them it's there: they may want to commit it. To put it somewhere else, add `--settings path/to/name.tapcap` to the first take. Takes go in `~/Movies/TapCap`, whatever `--settings` says. To put later ones somewhere else, change `takesFolder` in the project file.

Find the names of tests with `tapcap tests App.xcodeproj`, then `tapcap tests App.xcodeproj --scheme App`, or `tapcap tests path/to/android-project`.

- **It can take minutes:** it builds the test, runs it, then renders. Run it in the background or with a long timeout. To stop early and keep what was recorded, send it one Ctrl-C (SIGINT). A second one, once it's rendering, stops that too and leaves the take without its videos. Never kill it.
- **Read what it prints, not just the exit code.** Look for lines starting with `Warning:`. A take whose test failed still finishes normally. It prints `It passed` or `It failed`, how many touches there were, and `Take:` with the take's folder.
- **Leave the device alone during a take.** Don't run anything else on it.

If it stops with an error:

- **More than one device is running:** it lists them, with their IDs. Ask which to use unless it's clear, then add `--device`.
- **Something is already running on the device,** such as another Maestro session: it says what. Stopping it ends someone's session, so ask first. Then add `--stop-running-driver`.

## What a take makes

In the take's folder:

| File | What it is |
|---|---|
| `Original/combined.mp4` | The recording with the touches drawn in. Usually what people want. |
| `Original/recording.mov` | The recording alone. |
| `Original/touch-overlay.mov` | The touches alone on a transparent background, to put above the recording in a video editor. |
| `output.log` | What the test and its build printed. Read it when a test fails. |

The project can ask for more sizes, each in a folder of its own with the same three files. Give the person a link to the video they need, with just the file's name as the text.

`tapcap list` lists the takes of the last project used. For another, give it the `.tapcap` file, not the Xcode project; `tapcap show` works the same way. `tapcap delete <take folder>` moves one to the Trash: only when asked.

## Change how it looks

Change the style, then draw the newest take again without recording it again:

```bash
tapcap style --preset ring.Pop --color "#FF9500" --effects neon
tapcap overlay
```

This also makes any outputs you've added since the take. `tapcap overlay <take folder>` does an older one. It uses the project file the take was recorded with.

Drawing a take again replaces its videos. To keep one take in several styles, save a copy of each: `tapcap overlay --save-copy path/to/name.mp4`. Add `--output square`, for example, to copy one of the extra videos instead.

Videos are rendered at 60 frames a second, unless the person turned that off in TapCap's Settings. `--fps 30` or `--fps 60`, on `tapcap take` or `tapcap overlay`, changes it for one render. App Store previews are always 30.

**If the project file has been moved,** give its new path to every command: `tapcap overlay path/to/name.tapcap`, and the same for `take`, `style`, `list`, and `show`. Without it they look in the old place, and a take folder is drawn in the style saved when it was recorded.

| Option of `tapcap style` | Values |
|---|---|
| `--preset` | A preset, like `ring.Filled`, or one the person saved, like `"saved.My Pop"`. A built-in one keeps the color, size, and effects there are. |
| `--color` | `"#RRGGBB"` |
| `--size` | The touch's size in video pixels, 30 to 200 |
| `--effects` | All the effects to have on, like `neon,ripple`, or `none`. Any others are turned off. |
| `--outputs` | All the extra videos to make: any of `appStorePreview`, `square`, and `widescreen`, or `none` |
| `--status-bar` | Records with a clean status bar: 9:41 (12:00 on Android), and full battery and signal. `--no-status-bar` turns it off. Only changes new takes. |

`tapcap style --list` shows every preset, and the effects each style offers. With no options, `tapcap style` shows the style as it is.

For anything else, edit the project file, which is JSON. `tapcap show` prints it, with its path at the top. `takesFolder` is where new takes go, and `letterboxColor` is the color around the screen in square and widescreen videos.

**Change only what was asked for.** The project file lists every setting so people can see them all, not because they need changing.

## App Store previews

1. Record a take, which makes the project file if there isn't one.
2. Run `tapcap style --outputs appStorePreview`, with any changes to the style, then `tapcap overlay`. Later takes make it by themselves.
3. Send the person `App Store/combined.mp4` from the take's folder. It's a size App Store Connect accepts.

- It's for iPhone and iPad only. Android takes skip it.
- Apple takes previews 15 to 30 seconds long, and `tapcap overlay` warns when one isn't. The app opening at the start of a test is left out and doesn't count, so aim for a few seconds more than 15.
- If it's too short, give the person the video, say plainly that App Store Connect won't take it, and offer to write a longer test. Don't change the one they have.
- TapCap isn't a video editor. For titles, music, or cuts, the person needs one.

## Rules

- Keep the person up to date in the chat, not only in your reasoning, which they may never see. Before you do any of these, say so in a sentence: write or change a Maestro flow or a test, record a take, record again and what was wrong with the last one, or change the style. Say how each take turned out, too. Leave out routine steps.
- Before you first see or tap the app on a simulator or emulator, ask the person which tool to use. If you have a tool that asks questions with choices to pick from, use it. Offer only the tools you have that work on that device, such as Xcode's MCP server for iOS or `adb` for Android, and always put computer use last. Ask once, then keep to their choice.
- If you can't open that tool's screenshots, ask for access to the folder they're in, even if the person gave it in another chat: each chat needs its own. If you still can't, ask the person whether to use the next tool, computer use included. Work from the code alone only if there's no way to see the app, or they say to.
- Never change the person's app without asking them first: not its code, its resources, or its project settings. That includes small things, like adding an ID so a test can find a button. Maestro flows and UI tests are different: you can write and change those for the recording.
- Check the result before saying it's done. The test passed, and the number of touches is about what the test makes: none means something went wrong. Then look at some frames, if you can. A video starts once the app is open, but it can still show the app loading, or end on the home screen, and the person may need to trim that in a video editor. To keep the app opening in the video, set `startWhenAppIsOpen` to `false` in the project file and record again.
