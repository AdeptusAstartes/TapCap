# Xcode projects

Everything that answers "which UI tests can I record?" lives here: finding Xcode projects in a
folder, listing their schemes, and listing the tests each scheme runs. Running a test during a take
is a different job, and lives in `Runners/XCUITestRunner.swift`.

The thing to understand first: **Xcode has no list of tests to read.** A scheme (or the test plan it
uses) names test *targets*. Which tests are in those targets is only known once they're built, so
asking costs a build: seconds for a small app, minutes for a big one. Everything here exists to
avoid that build without ever showing an out-of-date list.

## Two goals that pull against each other

**Accuracy: when the tests change, the list changes,** whether TapCap was open at the time or not.

**Performance: never build unless something that matters changed.** Not on launch, not when another
simulator is chosen, not when a file is saved without changes.

Building every time would be accurate and slow. Never rebuilding would be fast and wrong. What
settles it is knowing exactly which files decide the list, and noticing when their contents change.

```
 tapcap tests App.xcodeproj --scheme App
        │
        ▼
 UITestInputs.find         which files decide this scheme's tests?
        │
        ▼
 UITestInputs.fingerprint  one hash of their contents + the Xcode version
        │
        ▼
 TestListStore.load        is there a saved list with the same fingerprint?
        │
        ├── yes ──► the saved list. Nothing is built; no simulator is needed.
        │
        └── no ───► build the tests, list them, save the list with its fingerprint
```

## The parts

| File | What it does |
|---|---|
| `XcodeProjectManager.swift` | The way in. Finds projects, lists schemes, and gives a scheme's tests, saved or built. |
| `UITestInputs.swift` | Finds the files that decide a scheme's tests, and fingerprints them. |
| `TestListStore.swift` | Saves and loads test lists. |
| `TestListFollowUps.swift` | Decides when a change to the files means checking again. |
| `UITestChoice.swift` | What can be recorded from a list of tests: each test, and whole classes and targets. |
| `BuildStep.swift` | Turns xcodebuild's output into words ("Compiling PreviewTests.swift") to show while building. |

## Accuracy

### Which files count

- the scheme file, shared or the user's own
- its test plans (`.xctestplan`), if it uses them; otherwise the targets named in the scheme itself.
  Many projects have no test plan, so both are read.
- the project file, which says what belongs to each target
- the test targets' sources: whole folders for folder-based targets (Xcode 16 and later), single
  files for group-based ones

App code isn't on the list, so editing the app never rebuilds the tests.

Projects, workspaces, and schemes are read with [XcodeProj](https://github.com/tuist/XcodeProj), not
by hand. Xcode's formats change (Xcode 27.2 introduced a JSON `project.xcproj`), and the library
keeps up with them. Test plans are small JSON files that TapCap decodes itself.

### When the files can't be worked out

A scheme Xcode generated and never saved has no file to read, and a project format may be newer than
the library. Then **every file in the project's folder counts** (`isPrecise` is false). The list
stays right; the price is that editing app code can rebuild it.

### Contents, not dates

The fingerprint hashes what's in the files. Dates alone go wrong both ways: a git checkout can touch
files without changing them, which would build for nothing, and a restored file can keep its old date,
which would hide a change.

The Xcode version is part of the fingerprint, because a new Xcode may list tests differently.

## Performance

- **Only changed files are read.** Each file's size and date are saved with its hash, and a file whose
  size and date both match isn't read again (git does the same).
- **A current list costs almost nothing.** For the repo's small test app, the saved list takes under
  0.1 s, where building takes about 6 s.
- **The simulator is only asked for when a build is needed.** The tests are the same on every
  simulator, so choosing another one changes nothing.
- **Builds use Xcode's usual DerivedData,** so after the first one they're incremental.

## Where lists are saved

`~/Library/Caches/TapCap/TestLists/`, one JSON file per project and scheme. Never in the project: that
would put TapCap's files in someone's git status. They're caches because they can always be made again;
deleting them costs one build.

## While a project is open

The app asks for a list by running `tapcap tests --json`. Before reading or building anything, that
answers with the paths that decide the tests (`watch`). `UITestsViewModel` hands them to
`FileWatcher`, which uses macOS's file events (FSEvents) and reports everything since just before the
command started, so no change falls in between. About a second after a change, the app asks again.
That question is cheap, so it's asked on any change; the fingerprint decides whether it leads to a
build.

**A change during a build** isn't dropped. `TestListFollowUps` remembers it, and the tests are checked
again afterwards. Some projects change their own files as they build (a script that writes a version
number), which would go on forever, so at most three checks follow each other without a quiet spell.

**When listing fails,** the mistake can be anywhere in what's built, app code included, so the whole
project folder is watched until the tests list again. The failure is saved with a stamp of that
folder's sizes and dates. Checks the app makes by itself (`--keep-failure`) report the same failure
until something changes, instead of building a broken project again and again.

**Refresh Tests** (`tapcap tests --refresh`) always builds.

## Limits

- Tests a target *inherits* from a class in another target or package aren't tracked: editing that
  class doesn't update the list. Refresh Tests does.
- A file changed without its size or date changing isn't noticed.
