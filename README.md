# Adept

> [!NOTE]
> Vibe-coded with ❤️ by Claude Code. Guided every step of the way by an expert software developer.

Adept records scripted tests on iOS simulators and Android emulators, and draws the touches.

## Opening your project

Open the folder your app is in. Adept looks there, and in the folders directly inside it, for:

| Looks for | What makes it one |
|---|---|
| **Maestro flows** | a `.yaml` or `.yml` file with an `appId:` or `url:` line above its steps |
| **iOS UI tests** | an `.xcodeproj` or `.xcworkspace` with a UI test target |
| **Android UI tests** | a Gradle project (`gradlew`) with a `src/androidTest` folder in one of its modules |

The first time you open a project, Adept asks where to keep its settings file and its takes. If it has more
than one kind of test, it asks which to use. File ▸ Project Settings… changes any of that later.

### Maestro flows

What the file or its folder is called doesn't matter. The line does:

```yaml
appId: com.example.app
---
- launchApp
- tapOn: "Sign in"
```

`appId` is the app Maestro opens, and a flow for a website has `url` instead. Maestro won't run a flow without
one of them, so yours already have it. Adept only checks that the line is there, to tell flows from other YAML
files like `docker-compose.yml`. It doesn't matter which app it names.

At the top, Adept lists the flows Maestro itself would run from that folder: the ones directly in it, or the
ones your `config.yaml` names under `flows:`. Flows in subfolders are below, by folder. Those are often helpers
for other flows, but you can record one by itself. Recording a flow runs only that flow, and the ones it calls.

### Android UI tests

Adept records JUnit 4 tests, marked `@Test`, in a module's `src/androidTest` folder or the folder for one build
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

Adept never edits your source code to work around this.
