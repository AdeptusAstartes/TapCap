//
//  TouchFrame.swift
//  Adept
//
//  Created on 12/16/26.
//

/// Everything to draw for one moment of the video: lenses (distortion effects),
/// shapes (discs, rings, lines), rings of fire, and the fire trails swipes leave.
public struct TouchFrame: Equatable, Sendable {
    public var lenses: [LensDraw] = []
    public var shapes: [ShapeDraw] = []
    public var fires: [FireDraw] = []
    public var fireTrails: [FireTrailDraw] = []

    /// The trails' points along their paths (x, y, heat, unused), which each `FireTrailDraw`
    /// indexes into.
    public var trailPoints: [SIMD4<Float>] = []

    public var isEmpty: Bool {
        return self.lenses.isEmpty && self.shapes.isEmpty && self.fires.isEmpty && self.fireTrails.isEmpty
    }

    public init() {
    }

    /// Adds another frame's drawing on top of this one's.
    public mutating func append(contentsOf other: TouchFrame) {
        let offset = UInt32(self.trailPoints.count)
        self.lenses.append(contentsOf: other.lenses)
        self.shapes.append(contentsOf: other.shapes)
        self.fires.append(contentsOf: other.fires)
        self.trailPoints.append(contentsOf: other.trailPoints)

        for var trail in other.fireTrails {
            trail.first += offset
            self.fireTrails.append(trail)
        }
    }
}

/// A band of flames along the path a swipe took, burning hottest where the finger just was and
/// dying down behind it.
///
/// The layout matches `FireTrailDraw` in `ShaderLayouts.swift` (40 bytes).
public struct FireTrailDraw: Equatable, Sendable {

    /// The rectangle the flames fit in, in video pixels.
    public var low: SIMD2<Float>
    public var high: SIMD2<Float>

    /// The trail's points, in `TouchFrame.trailPoints`, oldest first.
    public var first: UInt32
    public var count: UInt32

    /// Seconds, ever-increasing: drives the flames' churn.
    public var time: Float

    /// How far the flames reach from the path at full heat, in pixels.
    public var reach: Float

    /// Pixels per unit of the flames' noise.
    public var textureSize: Float

    private var padding: Float = 0

    public init(low: SIMD2<Float>, high: SIMD2<Float>, first: UInt32, count: UInt32, time: Float, reach: Float, textureSize: Float) {
        self.low = low
        self.high = high
        self.first = first
        self.count = count
        self.time = time
        self.reach = reach
        self.textureSize = textureSize
    }
}

/// How a ring of fire lights.
public enum FireMode: String, CaseIterable, Codable, Sendable {

    /// Two fronts race up the sides from the bottom and flare where they meet at the top.
    case collide

    /// One front runs once around the ring.
    case trace

    /// The whole ring catches at once.
    case blaze
}

/// One ring of fire for the GPU. The shader works out where the fire fronts are from `age`.
///
/// The layout matches `FireDraw` in `ShaderLayouts.swift` (48 bytes).
public struct FireDraw: Equatable, Sendable {

    /// The ring's center and radius, in video pixels.
    public var center: SIMD2<Float>
    public var radius: Float

    /// How far the flames lick out from the ring, in pixels.
    public var reach: Float

    /// Seconds, ever-increasing: drives the flames' churn.
    public var time: Float

    /// Seconds since the touch began.
    public var age: Float

    /// Seconds for the fire fronts to light the whole ring.
    public var travel: Float

    /// When the burnout starts, and how long it takes, in seconds since the touch began.
    public var burnStart: Float
    public var burnout: Float

    /// `FireMode` as a number: 0 collide, 1 trace, 2 blaze.
    public var mode: Float

    /// Pixels per unit of the flames' noise: bigger makes larger, smoother tongues.
    public var textureSize: Float

    private var padding: Float = 0

    public init(center: SIMD2<Float>, radius: Float, reach: Float, time: Float, age: Float, travel: Float, burnStart: Float, burnout: Float, mode: FireMode, textureSize: Float) {
        self.center = center
        self.radius = radius
        self.reach = reach
        self.time = time
        self.age = age
        self.travel = travel
        self.burnStart = burnStart
        self.burnout = burnout
        self.textureSize = textureSize

        switch mode {
        case .collide:
            self.mode = 0

        case .trace:
            self.mode = 1

        case .blaze:
            self.mode = 2
        }
    }
}

/// Which lens a `LensDraw` is.
public enum LensKind: Float, Sendable {
    case ripple = 0
    case glass = 1
    case dent = 2
    case shockwave = 3
    case smear = 4
    case glitch = 5
}

/// A distortion effect: an area (a disc, or for Smear and Glitch a band) where the
/// footage is redrawn rippled, magnified, dented, squeezed, smeared or glitched. Drawn under every shape, and only where the footage is at hand (the overlay
/// export, the combined video and the Live Simulator).
///
/// The layout matches `LensDraw` in `ShaderLayouts.swift` (48 bytes).
public struct LensDraw: Equatable, Sendable {
    public var center: SIMD2<Float>

    /// How far out it reaches, in pixels.
    public var radius: Float

    public var kind: Float

    /// How strongly it shows, 0 to 1 (it fades with the indicator).
    public var opacity: Float

    /// Ripple: the wave front's distance from the center, the distance between crests, how far
    /// the water rises and falls (pixels), and the crests' light.
    /// Glass: magnification, how far the rim bends (pixels), color fringes, and the rim's light.
    /// Dent: how deep (negative bulges, as it springs back), and the shade.
    /// Shockwave: the ring's distance from the center, its thickness and squeeze (pixels), and
    /// the color split.
    /// Smear: how far it drags (pixels), the band's width (pixels), and the finger's position
    /// (third, fourth) and where the smeared path starts (fifth, sixth); `center` is between them.
    /// Glitch: how strong (0 to 1), which flicker step it's on, how far slices jump and colors
    /// split (pixels), and the slices' height (pixels).
    public var first: Float = 0
    public var second: Float = 0
    public var third: Float = 0
    public var fourth: Float = 0
    public var fifth: Float = 0
    public var sixth: Float = 0
    public var padding: Float = 0

    public init(center: SIMD2<Float>, radius: Float, kind: LensKind, opacity: Float) {
        self.center = center
        self.radius = radius
        self.kind = kind.rawValue
        self.opacity = opacity
    }
}
