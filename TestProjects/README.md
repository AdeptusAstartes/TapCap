# Test projects

Small projects that are set up in ways `TestBed/` isn't, to check that Adept finds, builds and runs the right
test in them. Each is as small as it can be: one screen, one button, and tests that tap it once. Whether Adept
draws gestures correctly is `TestBed/`'s job.

Open one at a time in Adept.

## `android-variants`

What Adept should offer:

| Module | Variant | Tests |
|---|---|---|
| `:app` | `freeDebug` | `EveryVariantTest`, `FreeOnlyTest` |
| `:app` | `paidDebug` | `EveryVariantTest` |
| `:library` | `debug` | `TapButtonTest` |

The free and paid apps have different IDs, and their button shows which one is running until it's tapped. The
library's test runs without any app installed.

It also covers two smaller things: a test runner that isn't the standard one, and a build folder that's been
moved.

It's written with Android's views instead of Compose, so Adept is tried with both.
