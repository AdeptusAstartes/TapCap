//
//  Ring.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// How a ring moves. The preset's choice, so the editor doesn't show it.
public enum RingMotion: String, Codable, Sendable {

    /// A circle that stays while the finger is down, then fades.
    case stays

    /// A dot whose hole opens faster than its edge grows, so it opens into a ring that thins to a hairline.
    case opens

    /// Rings sent out one after another, like sonar, with nothing at the center.
    case echoes
}

/// A dot opening into a ring. Sizes are fractions of the touch size.
public struct RingOpening: Equatable, Codable, Sendable {

    /// The dot's size, and the ring's size when it's done.
    public var start: Double = 0.5
    public var end: Double = 1.5

    /// How much faster the hole opens than the edge grows.
    public var holeSpeed: Double = 3

    /// Seconds it takes to open.
    public var length: Double = 0.45

    public init() {
    }
}

/// Rings sent out one after another.
public struct RingEchoes: Equatable, Codable, Sendable {

    /// Rings sent out per touch, and seconds between them.
    public var count: Int = 1
    public var interval: Double = 0.12

    /// How big each ring grows (a multiple of the touch size), and in how many seconds.
    public var growth: Double = 3
    public var length: Double = 0.7

    public init() {
    }
}

/// Ring's own settings, saved under "style.ring".
public struct RingSettings: Equatable, Codable, Sendable {
    public var motion: RingMotion = .stays

    /// For a ring that stays: how far the light spreads past the outline's edges, as a fraction of the touch
    /// size (0 is crisp).
    public var softness: Double = 0

    public var opening = RingOpening()
    public var echoes = RingEchoes()

    public init() {
    }
}

/// A circle with an outline, filled or not (TapCap's default), that moves one of three ways (`RingMotion`): it
/// stays, it's a dot that opens into a ring, or it sends out rings. A dot waits until the finger lifts (at once,
/// for a tap); on a swipe it follows the finger and opens where it lifts.
public enum Ring: Indicator {
    public static let kind = IndicatorKind.ring
    public static let title = "Ring"

    // MARK: - Presets
    public static var tuned: TouchStyle {
        return RingFilledBurstPreset().style
    }

    public static var presets: [any StylePreset] {
        return self.presetGroups.flatMap { group in
            return group.presets
        }
    }

    /// By how far they spread, from a little to a lot.
    public static var presetGroups: [StylePresetGroup] {
        return [
            StylePresetGroup(title: "Swell", presets: [RingFilledPreset(), RingOutlinePreset(), RingBoldPreset(), RingHaloPreset()]),
            StylePresetGroup(title: "Burst", presets: [RingFilledBurstPreset(), RingOutlineBurstPreset(), RingPopPreset(), RingSnapPreset()]),
            StylePresetGroup(title: "Expansive", presets: [RingShockwavePreset(), RingPingPreset(), RingRadarPreset(), RingEchoPreset()])
        ]
    }

    // MARK: - Drawing
    /// Opening is the whole effect, so there's no glow.
    public static func hasGlow(style: TouchStyle) -> Bool {
        return style.ring.motion != .opens
    }

    public static func opensOnLift(style: TouchStyle) -> Bool {
        return style.ring.motion == .opens
    }

    /// Opening replaces the usual fade: it's done when the ring is. Echoes are done when the last one is.
    public static func endTime(of touch: Touch, standard: Double, in composer: TouchComposer) -> Double {
        let ring = composer.style.ring

        switch ring.motion {
        case .stays:
            return standard

        case .opens:
            return self.impactTime(of: touch, in: composer) + ring.opening.length

        case .echoes:
            return max(standard, Double(max(ring.echoes.count, 1) - 1) * ring.echoes.interval + ring.echoes.length)
        }
    }

    /// A dot opens when the finger lifts, even from a long press.
    public static func impactTime(of touch: Touch, in composer: TouchComposer) -> Double {
        switch touch.kind {
        case .tap:
            return 0

        case .longPress:
            return composer.style.ring.motion == .opens ? touch.move : 0

        case .swipe:
            return composer.travelTime(of: touch)
        }
    }

    /// The circle's edge, or the dot's (where it opens from).
    public static func edgeRadius(moment: TouchMoment) -> Double {
        let style = moment.style
        return style.touchSize * (style.ring.motion == .opens ? style.ring.opening.start : moment.scale) / 2
    }

    public static func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        switch moment.style.ring.motion {
        case .stays:
            if moment.style.ring.softness > 0 {
                self.drawSoft(moment: moment, into: &frame)
            } else {
                StyleParts.drawCircle(moment: moment, at: moment.here, scale: moment.scale, opacity: moment.opacity, into: &frame.shapes)
            }

        case .opens:
            self.drawOpening(moment: moment, into: &frame)

        case .echoes:
            self.drawEchoes(moment: moment, into: &frame)
        }
    }

    // The outline as a band of light that fades smoothly outward and inward.
    private static func drawSoft(moment: TouchMoment, into frame: inout TouchFrame) {
        if moment.opacity <= 0.01 {
            return
        }

        let style = moment.style
        let size = style.touchSize * moment.scale
        let spread = size * style.ring.softness
        var band = ShapeDraw(center: Motion.simdPoint(from: moment.here), outerRadius: Float(size / 2 + spread),
                             strokeWidth: Float(size * style.outlineWidth + spread * 2),
                             fill: moment.paint.premultiplied(opacity: style.fillOpacity * moment.opacity),
                             stroke: moment.paint.premultiplied(opacity: style.outlineOpacity * moment.opacity), softness: Float(max(spread, 1)))
        band.innerSoftness = Float(max(spread, 1))
        frame.shapes.append(moment.lit(outline: band))
    }

    // The dot until the finger lifts, then the ring it opens into.
    private static func drawOpening(moment: TouchMoment, into frame: inout TouchFrame) {
        let style = moment.style
        let opening = style.ring.opening
        let wait = self.impactTime(of: moment.touch, in: moment.composer)

        if moment.age < wait {

            // The dot is a ring whose outline fills it, so it opens without a jump.
            let radius = style.touchSize * opening.start / 2
            frame.shapes.append(moment.lit(outline: ShapeDraw(center: Motion.simdPoint(from: moment.position(at: moment.age)), outerRadius: Float(radius),
                                                              strokeWidth: Float(radius + 1), fill: .zero,
                                                              stroke: moment.paint.premultiplied(opacity: style.outlineOpacity * moment.flicker(age: moment.age)))))
            return
        }

        let progress = Motion.clamp(value: (moment.age - wait) / opening.length)
        let outer = style.touchSize * (opening.start + (opening.end - opening.start) * Motion.easeOut(value: progress)) / 2
        let hole = 1 - pow(1 - progress, opening.holeSpeed)
        let stroke = outer * (1 - hole)
        let opacity = progress < 0.5 ? 1 : 1 - (progress - 0.5) / 0.5

        if stroke < 0.25 || opacity <= 0.01 {
            return
        }

        frame.shapes.append(moment.lit(outline: ShapeDraw(center: Motion.simdPoint(from: moment.touch.to), outerRadius: Float(outer),
                                                          strokeWidth: Float(stroke), fill: .zero,
                                                          stroke: moment.paint.premultiplied(opacity: style.outlineOpacity * opacity))))
    }

    // The rings sent out so far, each from where the finger was when it was sent.
    private static func drawEchoes(moment: TouchMoment, into frame: inout TouchFrame) {
        let style = moment.style
        let echoes = style.ring.echoes

        for ring in 0..<max(echoes.count, 1) {
            let sent = Double(ring) * echoes.interval
            let progress = (moment.age - sent) / echoes.length

            if progress < 0 || progress > 1 {
                continue
            }

            let size = style.touchSize * (0.3 + (echoes.growth - 0.3) * Motion.easeOut(value: progress))
            let center = Motion.simdPoint(from: moment.position(at: sent))
            let opacity = style.outlineOpacity * (1 - progress) * moment.flicker(age: moment.age - sent)

            // A wake of light fading inward behind the ring, if an effect lights one (Neon).
            if moment.wake > 0 {
                let wake = style.touchSize * moment.wake
                var trail = ShapeDraw(center: center, outerRadius: Float(size / 2), strokeWidth: Float(wake),
                                      fill: .zero, stroke: moment.paint.premultiplied(opacity: opacity * 0.45))
                trail.innerSoftness = Float(wake)
                frame.shapes.append(trail)
            }

            frame.shapes.append(moment.lit(outline: ShapeDraw(center: center, outerRadius: Float(size / 2),
                                                              strokeWidth: Float(style.touchSize * style.outlineWidth), fill: .zero,
                                                              stroke: moment.paint.premultiplied(opacity: opacity))))
        }
    }
}
