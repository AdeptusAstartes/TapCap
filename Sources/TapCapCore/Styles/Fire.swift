//
//  Fire.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation
import simd

/// Fire's own settings, saved under "style.fire".
public struct FireSettings: Equatable, Codable, Sendable {

    /// How the ring lights, and how long its fire fronts take to light all of it.
    public var mode: FireMode = .collide
    public var travel: Double = 0.35

    /// How far the flames lick out from the ring, as a fraction of its radius.
    public var reach: Double = 0.55

    /// Seconds for a swipe's trail of flames to die down (to about a third); 0 leaves no trail.
    public var trail: Double = 0.25

    /// Seconds the ring keeps burning after the finger lifts (and the fronts finish), then how
    /// long it takes to burn out.
    public var dwell: Double = 0.15
    public var burnout: Double = 0.6

    public init() {
    }
}

/// A ring of fire around the finger: fire fronts light it (the shader works out where they are
/// from the touch's age), it smolders while the finger is down, then burns out. On a swipe it
/// travels with the finger, leaving a trail of flames. Fire burns in its own colors and draws
/// all of itself: none of the shared parts or effects.
public enum Fire: Indicator {
    public static let kind = IndicatorKind.fire
    public static let title = "Fire"
    public static let drawsSharedParts = false
    public static let usesColor = false

    /// Once the fronts have met and the whole ring is burning.
    public static let pictureTime = 0.42

    /// A ring of fire, in its own colors; nothing else is drawn.
    public static var tuned: TouchStyle {
        var style = TouchStyle()
        style.indicator = .fire
        style.touchSize = 120
        style.glowOpacity = 0
        style.pulse.enabled = false
        style.trail.kind = .none
        return style
    }

    public static var presets: [StylePreset] {
        let base = self.tuned

        // One front of low flames runs slowly around the ring.
        var trace = base
        trace.fire.mode = .trace
        trace.fire.travel = 0.9
        trace.fire.reach = 0.3
        trace.fire.dwell = 0.05

        // The whole ring catches at once, with tall flames that burn longer.
        var blaze = base
        blaze.fire.mode = .blaze
        blaze.fire.reach = 1.1
        blaze.fire.dwell = 0.5
        blaze.fire.burnout = 0.9

        return [
            StylePreset(name: "Collide", style: base),
            StylePreset(name: "Trace", style: trace),
            StylePreset(name: "Blaze", style: blaze)
        ]
    }

    /// How the ring lights is the preset's choice, so it isn't repeated here. Fire has none of the
    /// shared settings, so the two timings it uses are here too.
    public static func controls(style: TouchStyle) -> [SettingControl] {
        return [
            // Blaze catches all at once, so for it this is only how fast the first flames die down.
            .number(id: style.fire.mode == .blaze ? "fire.flare" : "fire.travel", title: style.fire.mode == .blaze ? "First flare" : "Spread time",
                    \.fire.travel, range: 0.05...1.5, unit: "s"),
            .number(id: "fire.reach", title: "Flame height", \.fire.reach, range: 0.1...1.5, unit: "×"),
            .number(id: "fire.trail", title: "Swipe trail", \.fire.trail, range: 0...1, unit: "s"),
            .number(id: "fire.dwell", title: "Keeps burning", \.fire.dwell, range: 0...1.5, unit: "s"),
            .number(id: "fire.burnout", title: "Burnout", \.fire.burnout, range: 0.1...2, unit: "s"),
            .number(id: "fire.hold", title: "Tap hold", \.timing.hold, range: 0...1, unit: "s"),
            .number(id: "fire.minimumSwipe", title: "Shortest swipe", \.minimumSwipe, range: 0...0.5, unit: "s")
        ]
    }

    public static func endTime(of touch: Touch, standard: Double, in composer: TouchComposer) -> Double {
        return self.burnStart(lift: composer.liftTime(of: touch), style: composer.style) + composer.style.fire.burnout
    }

    public static func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        let fire = moment.style.fire
        let radius = moment.style.touchSize / 2

        if moment.touch.kind == .swipe && fire.trail > 0 {
            self.drawTrail(moment: moment, into: &frame)
        }

        frame.fires.append(FireDraw(center: Motion.simdPoint(from: moment.here), radius: Float(radius), reach: Float(radius * fire.reach),
                                    time: Float(moment.now), age: Float(moment.age), travel: Float(fire.travel),
                                    burnStart: Float(self.burnStart(lift: moment.lift, style: moment.style)), burnout: Float(fire.burnout),
                                    mode: fire.mode, textureSize: Float(radius * 0.5)))
    }

    /// When the ring starts to burn out: a dwell after the finger lifts and the fronts have lit
    /// the whole ring, whichever is later.
    private static func burnStart(lift: Double, style: TouchStyle) -> Double {
        return max(lift, style.fire.travel) + style.fire.dwell
    }

    // Flames along the path the finger took, hottest where it just was. They die down behind it,
    // and the whole trail burns out with the ring.
    private static func drawTrail(moment: TouchMoment, into frame: inout TouchFrame) {
        let fire = moment.style.fire
        let radius = moment.style.touchSize / 2
        let age = moment.age
        let head = min(age, moment.composer.travelTime(of: moment.touch))
        let tail = max(0, head - fire.trail * 4)
        let burnStart = self.burnStart(lift: moment.lift, style: moment.style)
        let allOut = 1 - Motion.smoothstep(from: burnStart, to: burnStart + fire.burnout, value: age)
        let steps = 48

        if head <= tail || allOut <= 0 {
            return
        }

        var points: [SIMD4<Float>] = []

        for step in 0...steps {
            let then = tail + (head - tail) * Double(step) / Double(steps)
            let heat = exp(-(age - then) / fire.trail) * allOut
            let point = Motion.simdPoint(from: moment.position(at: then))
            points.append(SIMD4<Float>(point.x, point.y, Float(heat), 0))
        }

        let reach = Float(radius * fire.reach * 1.2)
        var low = SIMD2<Float>(points[0].x, points[0].y)
        var high = low

        for point in points {
            low = simd_min(low, SIMD2<Float>(point.x, point.y))
            high = simd_max(high, SIMD2<Float>(point.x, point.y))
        }

        // The flames reach `reach` down and further up (the shader's `upward`).
        low -= SIMD2<Float>(reach, reach * 1.7)
        high += SIMD2<Float>(reach, reach)

        frame.fireTrails.append(FireTrailDraw(low: low, high: high, first: UInt32(frame.trailPoints.count), count: UInt32(points.count),
                                              time: Float(moment.now), reach: reach, textureSize: Float(radius * 0.5)))
        frame.trailPoints.append(contentsOf: points)
    }
}
