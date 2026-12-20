//
//  Sonar.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// Sonar's own settings, saved under "style.sonar".
public struct SonarSettings: Equatable, Codable, Sendable {

    /// Rings sent out per touch, and seconds between them.
    public var rings: Int = 3
    public var interval: Double = 0.12

    /// How big each ring grows (a multiple of the touch size), and in how many seconds.
    public var growth: Double = 2.4
    public var length: Double = 0.5

    public init() {
    }
}

/// Rings sent out one after another from where the finger was when each was sent.
public enum Sonar: Indicator {
    public static let kind = IndicatorKind.sonar
    public static let title = "Sonar"

    /// An echo: thin rings traveling out and fading slowly, with nothing at the center.
    public static var tuned: TouchStyle {
        var style = TouchStyle()
        style.indicator = .sonar
        style.touchSize = 110
        style.outlineOpacity = 0.75
        style.outlineWidth = 0.02
        style.pulse.enabled = false
        style.sonar.rings = 4
        style.sonar.interval = 0.1
        style.sonar.growth = 3.2
        style.sonar.length = 0.8
        style.trail.kind = .dots
        style.trail.count = 5
        style.trail.width = 0.25
        return style
    }

    public static var presets: [StylePreset] {
        let base = self.tuned

        var radar = base
        radar.outlineOpacity = 0.6
        radar.sonar.rings = 6
        radar.sonar.interval = 0.07
        radar.sonar.growth = 4
        radar.sonar.length = 1

        var echo = base
        echo.outlineWidth = 0.045
        echo.outlineOpacity = 0.95
        echo.sonar.rings = 2
        echo.sonar.interval = 0.18
        echo.sonar.growth = 2.4

        // Neon: thin tubes with a wake of light behind each ring. Radar's many rings get a short
        // wake so they don't blur together; Echo's two get a long one.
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
            StylePreset(name: "Ping", style: base, effects: pingEffects),
            StylePreset(name: "Radar", style: radar, effects: radarEffects),
            StylePreset(name: "Echo", style: echo, effects: echoEffects)
        ]
    }

    public static var controls: [SettingControl] {
        return [
            .count(title: "Rings", \.sonar.rings, range: 1...8),
            .number(title: "Interval", \.sonar.interval, range: 0.02...0.5, unit: "s"),
            .number(title: "Growth", \.sonar.growth, range: 1...5, unit: "×"),
            .number(title: "Length", \.sonar.length, range: 0.1...1.5, unit: "s")
        ]
    }

    public static func endTime(of touch: Touch, standard: Double, in composer: TouchComposer) -> Double {
        let sonar = composer.style.sonar
        return max(standard, Double(max(sonar.rings, 1) - 1) * sonar.interval + sonar.length)
    }

    public static func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        let style = moment.style
        let sonar = style.sonar

        for ring in 0..<max(sonar.rings, 1) {
            let sent = Double(ring) * sonar.interval
            let progress = (moment.age - sent) / sonar.length

            if progress < 0 || progress > 1 {
                continue
            }

            let size = style.touchSize * (0.3 + (sonar.growth - 0.3) * Motion.easeOut(value: progress))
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
