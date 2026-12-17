# Adept

Adept records scripted tests on iOS simulators and Android emulators, and draws the touches.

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
