//
//  DiscSoftPreset.swift
//  TapCap
//
//  Created on 12/22/26.
//

/// A wide, faint glow with no edge anywhere, which comes on and dims slowly.
struct DiscSoftPreset: StylePreset {
    let name = "Soft"

    var style: TouchStyle {
        var style = TouchStyle()
        style.indicator = .disc
        style.outlineOpacity = 0
        style.outlineWidth = 0
        style.fillOpacity = 0.45
        style.disc.softness = 1
        style.timing.popIn = 0.2
        style.timing.startScale = 0.7
        style.timing.fadeOut = 0.45
        style.timing.swell = 0.25
        style.pulse.enabled = false
        style.trail.kind = .line
        style.trail.opacity = 0.18
        style.trail.length = 0.25
        return style
    }

    var settings: [SettingSection] {
        return [
            SettingSection(title: "Appearance", controls: [
                .slider(id: "fillOpacity", title: "Fill opacity", \.fillOpacity, range: 0...1),
                .slider(id: "disc.softness", title: "Softness", \.disc.softness, range: 0...1),
                .slider(id: "glowOpacity", title: "Glow opacity", \.glowOpacity, range: 0...1),
                .slider(id: "glowSize", title: "Glow size", \.glowSize, range: 1...3, when: { style in
                    return style.glowOpacity > 0
                })
            ]),
            SettingSection(title: "Motion", controls: [
                .slider(id: "timing.popIn", title: "Pop-in", \.timing.popIn, range: 0.01...0.4, unit: "s"),
                .slider(id: "timing.startScale", title: "Starting size", \.timing.startScale, range: 0...1),
                .slider(id: "timing.hold", title: "Tap hold", \.timing.hold, range: 0...1, unit: "s"),
                .slider(id: "timing.fadeOut", title: "Fade-out", \.timing.fadeOut, range: 0.02...1, unit: "s"),
                .slider(id: "timing.swell", title: "Swell while fading", \.timing.swell, range: 0...1),
                .toggle(id: "timing.spring", title: "Spring", \.timing.spring),
                .slider(id: "timing.springBounce", title: "Bounce", \.timing.springBounce, range: 0...0.9, when: { style in
                    return style.timing.spring
                })
            ]),
            SettingSection(title: "Pulse (taps and long presses)", controls: [
                .toggle(id: "pulse.enabled", title: "Pulse", \.pulse.enabled),
                .slider(id: "pulse.delay", title: "Delay", \.pulse.delay, range: 0...0.5, unit: "s", when: { style in
                    return style.pulse.enabled
                }),
                .slider(id: "pulse.length", title: "Duration", \.pulse.length, range: 0.05...1.5, unit: "s", when: { style in
                    return style.pulse.enabled
                }),
                .slider(id: "pulse.growth", title: "Growth", \.pulse.growth, range: 1...4, unit: "×", when: { style in
                    return style.pulse.enabled
                }),
                .slider(id: "pulse.opacity", title: "Opacity", \.pulse.opacity, range: 0...1, when: { style in
                    return style.pulse.enabled
                }),
                .slider(id: "pulse.width", title: "Width", \.pulse.width, range: 0.005...0.2, when: { style in
                    return style.pulse.enabled
                })
            ]),
            SettingSection(title: "Trail (swipes)", controls: [
                .trailMenu(id: "trail.kind", title: "Trail", \.trail.kind),
                .slider(id: "trail.length", title: "Length", \.trail.length, range: 0.02...0.6, unit: "s", when: { style in
                    return style.trail.kind != .none
                }),
                .slider(id: "trail.opacity", title: "Opacity", \.trail.opacity, range: 0...1, when: { style in
                    return style.trail.kind != .none
                }),

                // Ghosts are copies of the touch, so they have no width of their own.
                .slider(id: "trail.width", title: "Width", \.trail.width, range: 0.05...1.2, when: { style in
                    return style.trail.kind != .none && style.trail.kind != .ghosts
                }),
                .slider(id: "trail.taper", title: "Taper", \.trail.taper, range: 0...1, when: { style in
                    return style.trail.kind != .none && style.trail.kind != .ghosts
                }),
                .slider(id: "trail.sparkle", title: "Sparkle", \.trail.sparkle, range: 0...1, when: { style in
                    return style.trail.kind == .comet
                }),

                // Only these are made of separate marks.
                .stepper(id: "trail.count", title: "Count", \.trail.count, range: 1...20, when: { style in
                    return style.trail.kind == .ghosts || style.trail.kind == .dots
                }),
                .slider(id: "minimumSwipe", title: "Shortest swipe", \.minimumSwipe, range: 0...0.5, unit: "s")
            ])
        ]
    }

    var effects: EffectSettings {
        var effects = EffectSettings()
        effects.radiant.core = 0.6
        effects.radiant.falloff = 3
        effects.radiant.opacity = 0.7
        return effects
    }
}
