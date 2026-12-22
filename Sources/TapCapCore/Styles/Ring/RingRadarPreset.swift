//
//  RingRadarPreset.swift
//  TapCap
//
//  Created on 12/22/26.
//

/// Hairlines packed close together.
struct RingRadarPreset: StylePreset {
    let name = "Radar"

    var style: TouchStyle {
        var style = TouchStyle()
        style.outlineOpacity = 0.8
        style.outlineWidth = 0.016
        style.pulse.enabled = false
        style.trail.kind = .dots
        style.trail.count = 5
        style.trail.width = 0.25
        style.ring.motion = .echoes
        style.ring.echoes.count = 8
        style.ring.echoes.interval = 0.07
        style.ring.echoes.growth = 2.6
        style.ring.echoes.length = 1
        return style
    }

    var settings: [SettingSection] {
        return [
            SettingSection(title: "Appearance", controls: [
                .slider(id: "outlineOpacity", title: "Outline opacity", \.outlineOpacity, range: 0...1),
                .slider(id: "outlineWidth", title: "Outline width", \.outlineWidth, range: 0...0.25),
                .slider(id: "glowOpacity", title: "Glow opacity", \.glowOpacity, range: 0...1),
                .slider(id: "glowSize", title: "Glow size", \.glowSize, range: 1...3, when: { style in
                    return style.glowOpacity > 0
                })
            ]),
            SettingSection(title: "Ring", controls: [
                .stepper(id: "ring.echoes.count", title: "Rings", \.ring.echoes.count, range: 1...8),
                .slider(id: "ring.echoes.interval", title: "Time between rings", \.ring.echoes.interval, range: 0.02...0.5, unit: "s", when: { style in
                    return style.ring.echoes.count > 1
                }),
                .slider(id: "ring.echoes.growth", title: "Final ring size", \.ring.echoes.growth, range: 1...5, unit: "×"),
                .slider(id: "ring.echoes.length", title: "Ring duration", \.ring.echoes.length, range: 0.1...1.5, unit: "s")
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

                // The rings keep their own time, so only the trail fades when the finger lifts.
                .slider(id: "trail.fadeOut", title: "Fade-out", \.timing.fadeOut, range: 0.02...1, unit: "s", when: { style in
                    return style.trail.kind != .none
                }),
                .slider(id: "minimumSwipe", title: "Shortest swipe", \.minimumSwipe, range: 0...0.5, unit: "s")
            ])
        ]
    }

    var effects: EffectSettings {
        var effects = EffectSettings()

        // A short wake, so its many rings don't blur together.
        effects.neon.core = 0.5
        effects.neon.bloom = 0.12
        effects.neon.flicker = 0
        effects.neon.wake = 0.15
        return effects
    }
}
