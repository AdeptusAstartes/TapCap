//
//  RingBurst.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// Ring Burst's own settings, saved under "style.ringBurst". Sizes are fractions of the touch size.
public struct RingBurstSettings: Equatable, Codable, Sendable {

    /// The dot's size, and the ring's size when it's done.
    public var start: Double = 0.5
    public var end: Double = 1.5

    /// How much faster the hole opens than the edge grows.
    public var holeSpeed: Double = 3

    /// Seconds the burst takes.
    public var length: Double = 0.45

    public init() {
    }
}

/// Like Cardhop's App Store preview: a dot whose hole opens faster than its edge grows, so it
/// bursts into a ring that thins to a hairline. The dot waits until the finger lifts (at once,
/// for a tap); on a swipe it follows the finger and bursts where it lifts.
public enum RingBurst: Indicator {
    public static let kind = IndicatorKind.ringBurst
    public static let title = "Ring Burst"

    /// The burst is the whole effect, so there's no glow.
    public static let hasGlow = false
    public static let burstsOnLift = true

    /// Opaque, and the burst is the whole effect.
    public static var tuned: TouchStyle {
        var style = TouchStyle()
        style.indicator = .ringBurst
        style.touchSize = 120
        style.outlineOpacity = 1
        style.pulse.enabled = false
        style.trail.kind = .line
        style.trail.opacity = 0.6
        style.trail.length = 0.18
        return style
    }

    public static var presets: [StylePreset] {
        let base = self.tuned

        var shockwave = base
        shockwave.ringBurst.end = 2.2
        shockwave.ringBurst.length = 0.6
        shockwave.ringBurst.holeSpeed = 2

        var snap = base
        snap.ringBurst.end = 1.2
        snap.ringBurst.length = 0.3
        snap.ringBurst.holeSpeed = 4

        // Neon: the dot glows, and the ring it bursts into stays lit as it thins. Sparks fly as
        // it bursts, as far as the burst reaches.
        var popEffects = EffectSettings()
        popEffects.neon.core = 0.6
        popEffects.neon.bloom = 0.3
        popEffects.neon.flicker = 0
        popEffects.sparks.reach = 0.9
        popEffects.sparks.life = 0.4

        var shockwaveEffects = popEffects
        shockwaveEffects.neon.bloom = 0.4
        shockwaveEffects.sparks.count = 22
        shockwaveEffects.sparks.reach = 1.6
        shockwaveEffects.sparks.life = 0.6

        var snapEffects = popEffects
        snapEffects.neon.bloom = 0.22
        snapEffects.sparks.count = 10
        snapEffects.sparks.reach = 0.7
        snapEffects.sparks.life = 0.3

        return [
            StylePreset(name: "Pop", style: base, effects: popEffects),
            StylePreset(name: "Shockwave", style: shockwave, effects: shockwaveEffects),
            StylePreset(name: "Snap", style: snap, effects: snapEffects)
        ]
    }

    public static var controls: [SettingControl] {
        return [
            .number(title: "Start size", \.ringBurst.start, range: 0.1...1.5, unit: "×"),
            .number(title: "End size", \.ringBurst.end, range: 0.5...4, unit: "×"),
            .number(title: "Hole speed", \.ringBurst.holeSpeed, range: 1...8),
            .number(title: "Length", \.ringBurst.length, range: 0.1...1.5, unit: "s")
        ]
    }

    /// The burst replaces the usual fade: it's done when the burst is.
    public static func endTime(of touch: Touch, standard: Double, in composer: TouchComposer) -> Double {
        return self.impactTime(of: touch, in: composer) + composer.style.ringBurst.length
    }

    /// When the finger lifts, which is when it bursts.
    public static func impactTime(of touch: Touch, in composer: TouchComposer) -> Double {
        switch touch.kind {
        case .tap:
            return 0

        case .longPress:
            return touch.move

        case .swipe:
            return composer.travelTime(of: touch)
        }
    }

    /// The dot's edge (where it bursts from).
    public static func edgeRadius(moment: TouchMoment) -> Double {
        return moment.style.touchSize * moment.style.ringBurst.start / 2
    }

    public static func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        let style = moment.style
        let burst = style.ringBurst
        let wait = self.impactTime(of: moment.touch, in: moment.composer)

        if moment.age < wait {

            // The dot is a ring whose outline fills it, so it bursts open without a jump.
            let radius = style.touchSize * burst.start / 2
            frame.shapes.append(moment.lit(outline: ShapeDraw(center: Motion.simdPoint(from: moment.position(at: moment.age)), outerRadius: Float(radius),
                                                              strokeWidth: Float(radius + 1), fill: .zero,
                                                              stroke: moment.paint.premultiplied(opacity: style.outlineOpacity * moment.flicker(age: moment.age)))))
            return
        }

        let progress = Motion.clamp(value: (moment.age - wait) / burst.length)
        let outer = style.touchSize * (burst.start + (burst.end - burst.start) * Motion.easeOut(value: progress)) / 2
        let hole = 1 - pow(1 - progress, burst.holeSpeed)
        let stroke = outer * (1 - hole)
        let opacity = progress < 0.5 ? 1 : 1 - (progress - 0.5) / 0.5

        if stroke < 0.25 || opacity <= 0.01 {
            return
        }

        frame.shapes.append(moment.lit(outline: ShapeDraw(center: Motion.simdPoint(from: moment.touch.to), outerRadius: Float(outer),
                                                          strokeWidth: Float(stroke), fill: .zero,
                                                          stroke: moment.paint.premultiplied(opacity: style.outlineOpacity * opacity))))
    }
}
