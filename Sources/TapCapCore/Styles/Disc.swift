//
//  Disc.swift
//  TapCap
//
//  Created on 12/22/26.
//

/// Disc's own settings, saved under "style.disc".
public struct DiscSettings: Equatable, Codable, Sendable {

    /// How gradually its edge fades, as a fraction of the touch size (0 is crisp).
    public var softness: Double = 0

    public init() {
    }
}

/// A solid shape with no outline, from a crisp disc to a soft glow.
public enum Disc: Indicator {
    public static let kind = IndicatorKind.disc
    public static let title = "Disc"
    public static let hasOutline = false

    /// Barely there: a crisp, faint disc with a quick, small pop.
    public static var tuned: TouchStyle {
        var style = TouchStyle()
        style.indicator = .disc
        style.fillOpacity = 0.35
        style.outlineOpacity = 0
        style.outlineWidth = 0
        style.timing.popIn = 0.06
        style.timing.startScale = 0.8
        style.timing.swell = 0.05
        style.pulse.enabled = false
        style.trail.opacity = 0.3
        return style
    }

    public static var presets: [StylePreset] {
        let base = self.tuned

        // A wide, faint glow with no edge anywhere, which comes on and dims slowly.
        var soft = base
        soft.fillOpacity = 0.45
        soft.disc.softness = 1
        soft.timing.popIn = 0.2
        soft.timing.startScale = 0.7
        soft.timing.fadeOut = 0.45
        soft.timing.swell = 0.25
        soft.trail.kind = .line
        soft.trail.opacity = 0.18
        soft.trail.width = 0.5
        soft.trail.length = 0.25

        // A bright pool of light with a soft edge.
        var spotlight = soft
        spotlight.fillOpacity = 0.85
        spotlight.disc.softness = 0.3
        spotlight.timing.popIn = 0.1
        spotlight.timing.swell = 0.05

        // Radiant: a small, dim light for Subtle; a soft, wide one for Soft; a bright, tight one for
        // Spotlight.
        var subtleEffects = EffectSettings()
        subtleEffects.radiant.core = 0.6
        subtleEffects.radiant.opacity = 0.6
        subtleEffects.radiant.reach = 0.9
        subtleEffects.glint.size = 0.6
        subtleEffects.glint.life = 0.28

        var softEffects = EffectSettings()
        softEffects.radiant.core = 0.6
        softEffects.radiant.falloff = 3
        softEffects.radiant.opacity = 0.7

        var spotlightEffects = EffectSettings()
        spotlightEffects.radiant.core = 0.9
        spotlightEffects.radiant.falloff = 5
        spotlightEffects.radiant.reach = 0.9

        return [
            StylePreset(name: "Subtle", style: base, effects: subtleEffects),
            StylePreset(name: "Soft", style: soft, effects: softEffects),
            StylePreset(name: "Spotlight", style: spotlight, effects: spotlightEffects)
        ]
    }

    public static func controls(style: TouchStyle) -> [SettingControl] {
        return [
            .number(id: "disc.softness", title: "Softness", \.disc.softness, range: 0...1)
        ]
    }

    public static func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        if moment.opacity <= 0.01 {
            return
        }

        // The fade is centered on the touch's edge, so softening it doesn't change its size.
        let style = moment.style
        let size = style.touchSize * moment.scale
        let fade = size * style.disc.softness
        frame.shapes.append(ShapeDraw(center: Motion.simdPoint(from: moment.here), outerRadius: Float((size + fade) / 2), strokeWidth: 0,
                                      fill: moment.paint.premultiplied(opacity: style.fillOpacity * moment.opacity), stroke: .zero,
                                      softness: Float(fade)))
    }
}
