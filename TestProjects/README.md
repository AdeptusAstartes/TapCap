# Test projects

Small projects that are set up in ways `TestBed/` isn't, to check that TapCap finds, builds, and runs the right
test in them. Each is as small as it can be: one screen, one button, and tests that tap it once. Whether TapCap
draws gestures correctly is `TestBed/`'s job.

Open one at a time in TapCap.

## `android-variants`

What TapCap should offer:

| Module | Variant | Tests |
|---|---|---|
| `:app` | `freeDebug` | `EveryVariantTest`, `FreeOnlyTest` |
| `:app` | `paidDebug` | `EveryVariantTest` |
| `:library` | `debug` | `TapButtonTest` |

The free and paid apps have different IDs, and their button shows which one is running until it's tapped. The
library's test runs without any app installed.

It also covers two smaller things: a test runner that isn't the standard one, and a build folder that's been
moved.

It's written with Android's views instead of Compose, so TapCap is tried with both.

## `maestro-variety`

Only Maestro flows (YAML, nothing to build), laid out to try each of TapCap's rules for finding them. It has no
app: the flows are only listed, never run.

| File | Why it's there | What TapCap should do |
|---|---|---|
| `app-flows/`, `web-flows/` | two folders of flows, and none at the top | list both, by name |
| `app-flows/config.yaml` | `flows:` takes the top level and `onboarding/*` | not list it |
| `app-flows/login.yaml`, `checkout.yaml` | ordinary flows; `checkout` has a name and tags | list them at the top |
| `app-flows/broken.yaml` | a flow with a mistake in its steps | list it: it's still a flow |
| `app-flows/docker-compose.yml` | YAML without `appId` or `url` | not list it |
| `app-flows/onboarding/welcome.yaml` | in a subfolder `config.yaml` names | list it at the top |
| `app-flows/helpers/deep/reset.yaml` | a helper two folders down | list it under `helpers/deep` |
| `web-flows/home.yaml` | a flow for a website: `url` instead of `appId` | list it |
| `notes/settings.yaml` | a folder with no flows at all | not list the folder |

Opening `TestProjects/` itself finds only `android-variants`: these flows are deeper than TapCap looks.

