//
//  RingShockwavePreset.swift
//  TapCap
//
//  Created on 12/22/26.
//

/// A small dot that opens very wide, its ring thinning early so it stays light as it spreads.
struct RingShockwavePreset: StylePreset {
    let name = "Shockwave"

    var style: TouchStyle {
        var style = TouchStyle()
        style.outlineOpacity = 1
        style.pulse.enabled = false
        style.trail.kind = .line
        style.trail.opacity = 0.6
        style.trail.length = 0.18
        style.ring.motion = .opens
        style.ring.opening.start = 0.25
        style.ring.opening.end = 2.4
        style.ring.opening.length = 0.9
        style.ring.opening.holeSpeed = 6
        return style
    }

    var settings: [SettingSection] {
        return [
            SettingSection(title: "Appearance", controls: [
                .slider(id: "outlineOpacity", title: "Outline opacity", \.outlineOpacity, range: 0...1)
            ]),
            SettingSection(title: "Ring", controls: [
                .slider(id: "ring.opening.start", title: "Dot size", \.ring.opening.start, range: 0.1...1.5, unit: "×"),
                .slider(id: "ring.opening.end", title: "Final ring size", \.ring.opening.end, range: 0.5...4, unit: "×"),
                .slider(id: "ring.opening.holeSpeed", title: "Hole speed", \.ring.opening.holeSpeed, range: 1...8),
                .slider(id: "ring.opening.length", title: "Duration", \.ring.opening.length, range: 0.1...1.5, unit: "s")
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
        effects.neon.core = 0.6
        effects.neon.bloom = 0.4
        effects.neon.flicker = 0
        effects.sparks.count = 22
        effects.sparks.reach = 1.6
        effects.sparks.life = 0.6
        return effects
    }
}
