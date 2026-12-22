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

    /// `TouchStyle`'s defaults are Ring's look.
    public static var tuned: TouchStyle {
        return TouchStyle()
    }

    public static var presets: [StylePreset] {
        return self.presetGroups.flatMap { group in
            return group.presets
        }
    }

    /// By how far they spread, from a little to a lot.
    public static var presetGroups: [StylePresetGroup] {
        let base = self.tuned

        // Filled Burst without the fill: a crisp outline with nothing inside, and a line trail.
        var outlineBurst = base
        outlineBurst.fillOpacity = 0
        outlineBurst.outlineOpacity = 1
        outlineBurst.outlineWidth = 0.06
        outlineBurst.trail.kind = .line
        outlineBurst.trail.opacity = 0.45
        outlineBurst.trail.width = 0.2

        // Dots that open into rings. Opening is the whole effect: opaque, with no pulse.
        var pop = base
        pop.outlineOpacity = 1
        pop.pulse.enabled = false
        pop.trail.kind = .line
        pop.trail.opacity = 0.6
        pop.trail.length = 0.18
        pop.ring.motion = .opens

        // A small dot that opens very wide, its ring thinning early so it stays light as it spreads.
        var shockwave = pop
        shockwave.ring.opening.start = 0.25
        shockwave.ring.opening.end = 2.4
        shockwave.ring.opening.length = 0.9
        shockwave.ring.opening.holeSpeed = 6

        // A big dot that flicks open.
        var snap = pop
        snap.ring.opening.start = 1.1
        snap.ring.opening.end = 1.6
        snap.ring.opening.length = 0.24
        snap.ring.opening.holeSpeed = 2.5

        // One clean ring traveling out and fading.
        var ping = base
        ping.outlineOpacity = 0.95
        ping.outlineWidth = 0.045
        ping.pulse.enabled = false
        ping.trail.kind = .dots
        ping.trail.count = 5
        ping.trail.width = 0.25
        ping.ring.motion = .echoes
        ping.ring.echoes.growth = 2.4

        // Hairlines packed close together.
        var radar = ping
        radar.outlineOpacity = 0.8
        radar.outlineWidth = 0.016
        radar.ring.echoes.count = 8
        radar.ring.echoes.interval = 0.07
        radar.ring.echoes.growth = 2.6
        radar.ring.echoes.length = 1

        // Thick, slow rings, far enough apart to be seen one at a time.
        var echo = ping
        echo.outlineWidth = 0.1
        echo.ring.echoes.count = 3
        echo.ring.echoes.interval = 0.3
        echo.ring.echoes.growth = 2.3
        echo.ring.echoes.length = 0.9

        var filled = base
        filled.pulse.enabled = false

        var outline = outlineBurst
        outline.pulse.enabled = false

        // Nearly solid, with a thick outline, a big glow, and a press that bounces.
        var bold = filled
        bold.fillOpacity = 0.75
        bold.outlineOpacity = 1
        bold.outlineWidth = 0.12
        bold.glowOpacity = 0.6
        bold.glowSize = 1.9
        bold.timing.startScale = 0.4
        bold.timing.spring = true
        bold.timing.springBounce = 0.75
        bold.trail.opacity = 0.5

        // A thin, bright ring of light with soft edges, which opens outward a little as it fades.
        var halo = outline
        halo.outlineWidth = 0.04
        halo.ring.softness = 0.07
        halo.timing.popIn = 0.2
        halo.timing.startScale = 0.7
        halo.timing.fadeOut = 0.45
        halo.timing.swell = 0.3
        halo.trail.opacity = 0.35
        halo.trail.width = 0.5
        halo.trail.length = 0.25

        // Neon for each: thin outlines get a gentler core and a shorter bloom, so they read as
        // fine wire; heavy ones a hotter core and a wider bloom. Sparks, Glint and Charge are
        // bigger for Bold.
        var filledEffects = EffectSettings()
        filledEffects.neon.core = 0.5
        filledEffects.neon.bloom = 0.28

        var boldEffects = EffectSettings()
        boldEffects.neon.core = 0.65
        boldEffects.neon.bloom = 0.38
        boldEffects.neon.bloomOpacity = 0.75
        boldEffects.sparks.count = 20
        boldEffects.sparks.reach = 1.5
        boldEffects.sparks.size = 0.045
        boldEffects.glint.size = 1.2
        boldEffects.charge.flash = 2
        boldEffects.charge.motes = 12

        var outlineEffects = EffectSettings()
        outlineEffects.neon.core = 0.55
        outlineEffects.neon.bloom = 0.3
        outlineEffects.neon.bloomOpacity = 0.7

        // The dot glows, and the ring it opens into stays lit as it thins. Sparks fly as it opens, as
        // far as the ring reaches.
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

        // Neon: thin tubes with a wake of light behind each ring. Radar's many rings get a short
        // wake so they don't blur together; Echo's few get a long one.
        var pingEffects = EffectSettings()
        pingEffects.neon.core = 0.5
        pingEffects.neon.bloom = 0.15
        pingEffects.neon.flicker = 0
        pingEffects.neon.wake = 0.25

        var radarEffects = pingEffects
        radarEffects.neon.bloom = 0.12
        radarEffects.neon.wake = 0.15

        var echoEffects = pingEffects
        echoEffects.neon.core = 0.6
        echoEffects.neon.bloom = 0.22
        echoEffects.neon.wake = 0.4

        return [
            StylePresetGroup(title: "Swell", presets: [
                StylePreset(name: "Filled", style: filled, effects: filledEffects),
                StylePreset(name: "Outline", style: outline, effects: outlineEffects),
                StylePreset(name: "Bold", style: bold, effects: boldEffects),
                StylePreset(name: "Halo", style: halo, effects: outlineEffects)
            ]),
            StylePresetGroup(title: "Burst", presets: [
                StylePreset(name: "Filled Burst", style: base, effects: filledEffects),
                StylePreset(name: "Outline Burst", style: outlineBurst, effects: outlineEffects),
                StylePreset(name: "Pop", style: pop, effects: popEffects),
                StylePreset(name: "Snap", style: snap, effects: snapEffects)
            ]),
            StylePresetGroup(title: "Expansive", presets: [
                StylePreset(name: "Shockwave", style: shockwave, effects: shockwaveEffects),
                StylePreset(name: "Ping", style: ping, effects: pingEffects),
                StylePreset(name: "Radar", style: radar, effects: radarEffects),
                StylePreset(name: "Echo", style: echo, effects: echoEffects)
            ])
        ]
    }

    public static func controls(style: TouchStyle) -> [SettingControl] {
        switch style.ring.motion {
        case .stays:
            return [
                .number(id: "ring.softness", title: "Softness", \.ring.softness, range: 0...0.5)
            ]

        case .opens:
            return [
                .number(id: "ring.opening.start", title: "Dot size", \.ring.opening.start, range: 0.1...1.5, unit: "×"),
                .number(id: "ring.opening.end", title: "Final ring size", \.ring.opening.end, range: 0.5...4, unit: "×"),
                .number(id: "ring.opening.holeSpeed", title: "Hole speed", \.ring.opening.holeSpeed, range: 1...8),
                .number(id: "ring.opening.length", title: "Duration", \.ring.opening.length, range: 0.1...1.5, unit: "s")
            ]

        case .echoes:
            return [
                .count(id: "ring.echoes.count", title: "Rings", \.ring.echoes.count, range: 1...8),
                .number(id: "ring.echoes.interval", title: "Time between rings", \.ring.echoes.interval, range: 0.02...0.5, unit: "s"),
                .number(id: "ring.echoes.growth", title: "Final ring size", \.ring.echoes.growth, range: 1...5, unit: "×"),
                .number(id: "ring.echoes.length", title: "Ring duration", \.ring.echoes.length, range: 0.1...1.5, unit: "s")
            ]
        }
    }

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
