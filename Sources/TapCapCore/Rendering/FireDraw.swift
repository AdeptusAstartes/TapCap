//
//  FireDraw.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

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
