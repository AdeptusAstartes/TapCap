# Styles and presets

What a touch looks like. A **style** is a shape and how it moves: Ring, Disc, Fire. A **preset** is one
finished look within a style: Pop, Radar, Blaze. How either becomes pixels is in
[Drawing](../Drawing/README.md).

The thing to understand first: **to know what a preset does, open its file.** Its look, every setting
the editor shows for it, and how each effect is tuned for it are all there.

```
Styles/
    Ring/
        Ring.swift             the style: its saved settings, its list of presets, how it draws
        RingPopPreset.swift    one preset: its look, the settings it shows, its effect tuning
        RingRadarPreset.swift
        ...
    Disc/
    Fire/
    TouchStyle.swift           every setting, as saved in a TapCap file
    Indicator.swift            what a style has to have, and the list of styles
    StylePreset.swift          what a preset has to have
    CustomPreset.swift         a preset someone saved, which is a file instead of code
    SettingControl.swift       the kinds of control: slider, stepper, switch, trail menu
```

## Why it repeats itself

The preset files look alike, and many list the same settings. That's on purpose.

**What it replaced.** The settings most styles have in common were listed once, in the app, and shown for
nearly every preset. So Pop had a Fill opacity slider that did nothing, because Pop has no fill. Nothing in
Pop's code said so, and someone adding a preset had no way to know. The presets themselves were built in one
long function, some starting as a copy of another, so finding out what one looked like meant tracing it back
through the others.

**What we chose instead.** Each preset writes out everything about itself:

- **Only what's listed is shown.** Nobody has to remember to hide a setting.
- **Presets don't depend on each other.** Changing Pop can't change Snap. If Snap's dot should go bigger than
  Pop's, give it a different range.
- **The app knows nothing about any one setting.** It draws whatever the preset lists, so a new preset needs
  no code in the app.
- **You can start by copying a file.** Copy the preset closest to yours, rename it, and change it. There's
  nothing else to learn first.

The cost is that changing a setting everywhere means changing several files. We think that's a fair price for
code you can read from top to bottom. **Please don't pull the lists out into something shared.** We tried a
list per style, and it meant looking in two files to understand one preset.

Two things are written once, because they aren't about any one preset:

- **Drawing.** Trails, pulses, and glows are drawn the same way for every style that has them, in `StyleParts`.
- **Where values are saved.** Fill opacity is one value in a TapCap file, whichever preset is picked.

## Settings

Each line in a preset's `settings` says which control the setting gets, its name, the value it changes, and
its range:

```swift
.slider(id: "ring.opening.holeSpeed", title: "Hole speed", \.ring.opening.holeSpeed, range: 1...8)
```

- The `id` finds the explanation behind the setting's **?** button: `setting.<id>.help` in
  `App/Localizable.xcstrings`. The `title` needs an entry in `App/CoreNames.xcstrings`.
- `when` is for a setting that only matters sometimes: Bounce shows only while Spring is on.
- Changing a preset's settings doesn't change which settings show. The style remembers which preset it came
  from in `presetName`, so renaming a preset needs a step in `Upgrades.swift`.

Tests keep this honest. `SettingEffectTests` moves every setting each preset shows and fails if nothing
drawn changes, naming the preset and the setting. `SettingTextTests` fails if a setting has no name or
explanation. Neither can tell when a setting works but its name is misleading, so that's up to you.

## Presets people save

A preset someone saves from the editor (`CustomPreset`) isn't code. It's a `.tapcappreset` file in
`~/Library/Application Support/TapCap/Presets/`, read and saved by `PresetManager`.

- **It holds every value,** color, size, and effects included. Built-in presets leave those as they are.
- **It holds no controls.** It's a version of a built-in preset, named in its `presetName`, and shows that
  one's settings.
- **Projects don't depend on it.** A project keeps a full copy of its style, and the preset's ID in
  `customPresetID`. The ID never changes, so renaming a preset (its file) doesn't lose the projects using it. Without the file (on another Mac, say), it looks the same, and the editor shows it as a
  changed version of the built-in preset. Changing a saved preset doesn't change projects that used it.
- **It's upgraded like a TapCap file,** by the same steps in `Upgrades.swift`.

## Adding one

**A preset:** copy the closest one, name the file and its type after the style and the preset
(`RingPopPreset`), and add it to the style's `presets` or `presetGroups`.

**A style:** make its folder, with a type that conforms to `Indicator` and at least one preset. One preset has
to be the style's own look (`tuned`). Add a case to `IndicatorKind`, and if it has settings of its own, a
property for them on `TouchStyle`.
