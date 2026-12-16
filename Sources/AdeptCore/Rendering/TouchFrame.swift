//
//  TouchFrame.swift
//  Adept
//
//  Created on 12/16/26.
//

/// Everything to draw for one moment of the video: distortions (drawn first, under everything),
/// shapes (discs, rings, lines), rings of fire, and the fire trails swipes leave.
public struct TouchFrame: Equatable, Sendable {
    public var distortions: [DistortionBatch] = []
    public var shapes: [ShapeDraw] = []
    public var fires: [FireDraw] = []
    public var fireTrails: [FireTrailDraw] = []

    /// The trails' points along their paths (x, y, heat, unused), which each `FireTrailDraw`
    /// indexes into.
    public var trailPoints: [SIMD4<Float>] = []

    public var isEmpty: Bool {
        return self.distortions.isEmpty && self.shapes.isEmpty && self.fires.isEmpty && self.fireTrails.isEmpty
    }

    public init() {
    }

    /// Adds one draw of a distortion (its own GPU struct, see `Distortion`).
    public mutating func add<Draw>(distortion effect: Effect, draw: Draw) {
        // Padded to the struct's stride, as an array of them is laid out in a Metal buffer.
        var bytes = withUnsafeBytes(of: draw) { raw in
            return Array(raw)
        }

        bytes.append(contentsOf: [UInt8](repeating: 0, count: MemoryLayout<Draw>.stride - bytes.count))
        self.append(distortion: effect, bytes: ArraySlice(bytes))
    }

    /// A distortion's draws, as their GPU struct.
    public func draws<Draw>(of effect: Effect, as type: Draw.Type) -> [Draw] {
        guard let batch = self.distortions.first(where: { batch in
            return batch.effect == effect
        }) else {
            return []
        }

        return (0..<batch.count).map { index in
            return batch.bytes.withUnsafeBytes { bytes in
                return bytes.loadUnaligned(fromByteOffset: index * batch.stride, as: Draw.self)
            }
        }
    }

    private mutating func append(distortion effect: Effect, bytes: ArraySlice<UInt8>) {
        if let index = self.distortions.firstIndex(where: { batch in
            return batch.effect == effect
        }) {
            self.distortions[index].bytes.append(contentsOf: bytes)
            self.distortions[index].count += 1
            return
        }

        self.distortions.append(DistortionBatch(effect: effect, bytes: Array(bytes), count: 1, stride: bytes.count))
    }

    /// Adds another frame's drawing on top of this one's.
    public mutating func append(contentsOf other: TouchFrame) {
        let offset = UInt32(self.trailPoints.count)

        for batch in other.distortions {
            for index in 0..<batch.count {
                self.append(distortion: batch.effect, bytes: batch.bytes[index * batch.stride..<(index + 1) * batch.stride])
            }
        }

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

/// One distortion's draws for a frame, as the raw bytes of its GPU struct (each distortion has
/// its own), so they can be copied straight into a Metal buffer for its pipeline.
public struct DistortionBatch: Equatable, Sendable {
    public let effect: Effect
    public var bytes: [UInt8]
    public var count: Int

    /// Bytes per draw.
    public let stride: Int
}
