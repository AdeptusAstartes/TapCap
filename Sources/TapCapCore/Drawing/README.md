# Drawing a touch

How a touch becomes pixels. Four folders share the work, and this is the map of all of them.

The thing to understand first: **a frame is a function of time.** Nothing here animates, remembers the
last frame or runs a timer. Ask what a touch looks like at 3.217 s and you get the same answer every
time, whether it's for a video being written or the live view. That's what keeps the preview and the
exported video the same, and makes the drawing testable.

```
 Touch + TouchStyle + a moment
        │
        ▼
 TouchComposer      (Drawing)     when the touch appears, holds, fades; what's drawn, back to front
        │  TouchMoment: the touch at this moment, worked out once
        ├──► Indicator     (Styles)    the style draws itself: Ring, Disc, Fire
        └──► TouchEffect   (Effects)   each effect that's on adds to it
        │
        ▼
 TouchFrame         (Rendering)   a list of what to draw. Plain data: no GPU yet
        │
        ▼
 TouchRenderer      (Rendering)   Metal draws it into a video frame or the screen
```

## Where things go

- **`Styles/`**: what a touch looks like. `TouchStyle` is every setting, as saved in a TapCap file. Each
  style is a folder: `Ring.swift` has its settings and drawing, and each preset
  has a file beside it (`RingPopPreset.swift`), with its look and the controls the editor shows for it.
- **`Effects/`**: what can be added to a style. Each effect is one file, with its Metal code.
- **`Drawing/`**: the timing every touch shares, and the parts styles share (trails, pulses, glows).
- **`Rendering/`**: the GPU. It knows about shapes, not about touches.

Adding a style or an effect means one new file and a line or two where they're listed; `CLAUDE.md` has
the steps.

## Lighting and distortion

Most effects only add light on top, so the overlay video stays a transparent layer. A **distortion**
(Ripple, Glass, Dent and the like) redraws the app's own pixels, bent. It needs the recording to read
from, and the overlay then carries a copy of the app under each touch. Two things follow:

- Distortions are drawn first, under everything. Only one can be on.
- With no footage to read, they're left out rather than drawn wrong.

## Things that aren't obvious

- **Colors are premultiplied** from the shader to the file. Straight alpha gives touches dark fringes
  in a video editor.
- **The videos carry the recording's color tags.** Simulators record in Display P3, and an untagged
  video would be read as standard HD color, so the overlay wouldn't match the recording.
- **Landscape recordings are stored in portrait** and marked as turned. Touches are in the stored
  pixels, so everything is drawn in portrait and the output is marked the same way.
- **Shaders are compiled when TapCap starts**, from source in Swift strings. That way the `tapcap` binary
  works with no resource bundle beside it.
