//
//  Halo.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// Halo's own settings, saved under "style.halo".
public struct HaloSettings: Equatable, Codable, Sendable {

    /// The width of its band of light, as a fraction of the touch size.
    public var width: Double = 0.22

    /// How far the light spreads past the band's edges, as a fraction of the touch size.
    public var softness: Double = 0.3

    public init() {
    }
}

/// A band of light with no hard edge anywhere: it fades smoothly outward and inward, around a
/// faint glow at the center.
public enum Halo: Indicator {
    public static let kind = IndicatorKind.halo
    public static let title = "Halo"

    /// Diffuse: a faint band of light that blooms out slowly and dims, with no hard edge.
    public static var tuned: TouchStyle {
        var style = TouchStyle()
        style.indicator = .halo
        style.touchSize = 150
        style.fillOpacity = 0.06
        style.outlineOpacity = 0.4
        style.timing.popIn = 0.2
        style.timing.startScale = 0.7
        style.timing.fadeOut = 0.45
        style.timing.swell = 0.25
        style.pulse.enabled = false
        style.trail.kind = .line
        style.trail.opacity = 0.18
        style.trail.width = 0.5
        style.trail.length = 0.25
        return style
    }

    public static var presets: [StylePreset] {
        let base = self.tuned

        var spotlight = base
        spotlight.fillOpacity = 0.35
        spotlight.outlineOpacity = 0.5
        spotlight.halo.width = 0.35
        spotlight.halo.softness = 0.45

        // A thin, bright band of light with nothing inside.
        var rim = base
        rim.fillOpacity = 0
        rim.outlineOpacity = 0.9
        rim.glowOpacity = 0.4
        rim.halo.width = 0.1
        rim.halo.softness = 0.15
        rim.trail.opacity = 0.35

        // Radiant: a soft, wide light for Soft; a bright, tight one for Spotlight; a dim glow
        // with a hot pinpoint for Rim, so its band stays the star.
        var softEffects = EffectSettings()
        softEffects.radiant.core = 0.6
        softEffects.radiant.falloff = 3
        softEffects.radiant.opacity = 0.7

        var spotlightEffects = EffectSettings()
        spotlightEffects.radiant.core = 0.9
        spotlightEffects.radiant.falloff = 5
        spotlightEffects.radiant.reach = 0.9

        var rimEffects = EffectSettings()
        rimEffects.radiant.core = 1
        rimEffects.radiant.falloff = 7
        rimEffects.radiant.opacity = 0.6
        rimEffects.radiant.shimmer = 0.15

        return [
            StylePreset(name: "Soft", style: base, effects: softEffects),
            StylePreset(name: "Spotlight", style: spotlight, effects: spotlightEffects),
            StylePreset(name: "Rim", style: rim, effects: rimEffects)
        ]
    }

    public static var controls: [SettingControl] {
        return [
            .number(title: "Band width", \.halo.width, range: 0...0.6),
            .number(title: "Softness", \.halo.softness, range: 0...0.8)
        ]
    }

    public static func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        if moment.opacity <= 0.01 {
            return
        }

        let style = moment.style
        let size = style.touchSize * moment.scale
        let spread = size * style.halo.softness
        var band = ShapeDraw(center: Motion.simdPoint(from: moment.here), outerRadius: Float(size / 2 + spread),
                             strokeWidth: Float(size * style.halo.width + spread * 2),
                             fill: moment.paint.premultiplied(opacity: style.fillOpacity * moment.opacity),
                             stroke: moment.paint.premultiplied(opacity: style.outlineOpacity * moment.opacity), softness: Float(max(spread, 1)))
        band.innerSoftness = Float(max(spread, 1))
        frame.shapes.append(band)
    }
}
