//
//  Ring.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// A filled circle with an outline: the Python prototype's look, and TapCap's default style.
public enum Ring: Indicator {
    public static let kind = IndicatorKind.ring
    public static let title = "Ring"

    /// `TouchStyle`'s defaults are Ring's look.
    public static var tuned: TouchStyle {
        return TouchStyle()
    }

    public static var presets: [StylePreset] {
        let base = self.tuned

        // Barely there: a faint fill, a thin outline and a quick, small pop.
        var subtle = base
        subtle.fillOpacity = 0.18
        subtle.outlineOpacity = 0.7
        subtle.outlineWidth = 0.03
        subtle.timing.popIn = 0.06
        subtle.timing.startScale = 0.8
        subtle.timing.swell = 0.05
        subtle.pulse.enabled = false
        subtle.trail.opacity = 0.15

        // Loud: a heavy fill and outline, a big glow, a bigger pulse, and a springy press.
        var bold = base
        bold.fillOpacity = 0.6
        bold.outlineOpacity = 1
        bold.outlineWidth = 0.09
        bold.glowOpacity = 0.6
        bold.glowSize = 1.9
        bold.timing.spring = true
        bold.timing.springBounce = 0.6
        bold.pulse.opacity = 1
        bold.pulse.width = 0.06
        bold.pulse.growth = 2.8
        bold.trail.opacity = 0.5

        // A crisp outline with nothing inside, and a line trail.
        var outline = base
        outline.fillOpacity = 0
        outline.outlineOpacity = 1
        outline.outlineWidth = 0.06
        outline.trail.kind = .line
        outline.trail.opacity = 0.45
        outline.trail.width = 0.2

        // Neon for each: thin outlines get a gentler core and a shorter bloom, so they read as
        // fine wire; heavy ones a hotter core and a wider bloom. Sparks, Glint and Charge are
        // smaller and quicker for Subtle, bigger for Bold.
        var filledEffects = EffectSettings()
        filledEffects.neon.core = 0.5
        filledEffects.neon.bloom = 0.28

        var subtleEffects = EffectSettings()
        subtleEffects.neon.core = 0.4
        subtleEffects.neon.bloom = 0.2
        subtleEffects.neon.bloomOpacity = 0.55
        subtleEffects.neon.flicker = 0.4
        subtleEffects.sparks.count = 8
        subtleEffects.sparks.reach = 0.7
        subtleEffects.sparks.life = 0.35
        subtleEffects.sparks.size = 0.025
        subtleEffects.glint.size = 0.6
        subtleEffects.glint.life = 0.28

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

        return [
            StylePreset(name: "Filled", style: base, effects: filledEffects),
            StylePreset(name: "Subtle", style: subtle, effects: subtleEffects),
            StylePreset(name: "Bold", style: bold, effects: boldEffects),
            StylePreset(name: "Outline", style: outline, effects: outlineEffects)
        ]
    }

    public static func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        StyleParts.drawCircle(moment: moment, at: moment.here, scale: moment.scale, opacity: moment.opacity, into: &frame.shapes)
    }
}
