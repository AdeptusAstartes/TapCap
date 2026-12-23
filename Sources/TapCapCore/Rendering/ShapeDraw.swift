//
//  ShapeDraw.swift
//  TapCap
//
//  Created on 12/15/26.
//

/// One antialiased shape for the GPU: a disc or ring, or (when `tail` differs from `center`) a
/// tapered, fading line from the tail to the center, used for swipe trails.
///
/// The layout matches `ShapeDraw` in `ShaderLayouts.swift` (128 bytes, 16-byte aligned colors), so an
/// array of these is copied straight into a Metal buffer.
public struct ShapeDraw: Equatable, Sendable {

    /// Center of the disc, or the head of a line, in video pixels (origin at the top left).
    public var center: SIMD2<Float>

    /// The far end of a line. Equal to `center` for a disc.
    public var tail: SIMD2<Float>

    /// Outer edge, in pixels (the radius at the head, for a line).
    public var outerRadius: Float

    /// Width of the outline, measured inward from the outer edge, in pixels.
    public var strokeWidth: Float

    /// How many pixels the outer edge fades over (1 is crisp; the radius makes a soft glow).
    public var softness: Float

    /// A line's radius at its tail.
    public var tailRadius: Float

    /// Color inside the outline, premultiplied by its alpha.
    public var fill: SIMD4<Float>

    /// Color of the outline, premultiplied by its alpha.
    public var stroke: SIMD4<Float>

    /// A line's opacity at its tail, as a fraction of its opacity at the head.
    public var tailOpacity: Float

    /// How many pixels the inner edge of the outline fades over (0 is crisp). With either edge
    /// soft, edges fade along a smooth curve, like light, not a straight ramp.
    public var innerSoftness: Float = 0

    /// Lit drawing: how white-hot the middle of the outline (or line) is, 0 to 1.
    public var core: Float = 0

    /// Lit drawing: how many pixels the outline's (or line's) light blooms out past its edges,
    /// and how strongly. 0 draws flat.
    public var bloom: Float = 0
    public var bloomOpacity: Float = 0

    /// Radiant light: a disc of `fill` that's white-hot in the middle by this much and falls off
    /// like light. 0 draws it as an ordinary shape.
    public var radiant: Float = 0

    /// Radiant light: how tightly it gathers in the middle, how much it shimmers, and the time
    /// (seconds) the shimmer moves with.
    public var falloff: Float = 0
    public var shimmer: Float = 0

    /// Seconds, for anything that moves on its own (radiant shimmer, prism, plasma).
    public var time: Float = 0

    /// Prism: how much the color turns through the rainbow (0 is not at all; the shape must be
    /// painted pure red, see the shader), how fast (turns a second), and how many rainbows go
    /// around the shape.
    public var prism: Float = 0
    public var prismSpeed: Float = 0
    public var prismBands: Float = 1

    /// Plasma, on a lit ring: how turbulent its flowing energy is (0 is none) and how fast it
    /// flows around (radians a second).
    public var plasma: Float = 0
    public var plasmaSpeed: Float = 0

    // Separate floats, not a SIMD2 (alignment would break the layout).
    private var padding1: Float = 0
    private var padding2: Float = 0

    public init(center: SIMD2<Float>, outerRadius: Float, strokeWidth: Float, fill: SIMD4<Float>, stroke: SIMD4<Float>, softness: Float = 1) {
        self.center = center
        self.tail = center
        self.outerRadius = outerRadius
        self.strokeWidth = strokeWidth
        self.softness = softness
        self.tailRadius = outerRadius
        self.fill = fill
        self.stroke = stroke
        self.tailOpacity = 1
    }

    /// A filled line that narrows and fades from `head` back to `tail`.
    public init(lineFrom tail: SIMD2<Float>, to head: SIMD2<Float>, headRadius: Float, tailRadius: Float, color: SIMD4<Float>, tailOpacity: Float) {
        self.center = head
        self.tail = tail
        self.outerRadius = headRadius
        self.strokeWidth = 0
        self.softness = 1
        self.tailRadius = tailRadius
        self.fill = color
        self.stroke = SIMD4<Float>(0, 0, 0, 0)
        self.tailOpacity = tailOpacity
    }
}
