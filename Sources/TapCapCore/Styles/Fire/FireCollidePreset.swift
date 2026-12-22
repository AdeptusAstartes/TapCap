//
//  FireCollidePreset.swift
//  TapCap
//
//  Created on 12/22/26.
//

/// Two fronts run up the sides of the ring and flare where they meet.
struct FireCollidePreset: StylePreset {
    let name = "Collide"

    var style: TouchStyle {
        var style = TouchStyle()
        style.indicator = .fire
        style.touchSize = 120
        style.glowOpacity = 0
        style.pulse.enabled = false
        style.trail.kind = .none
        return style
    }

    var settings: [SettingSection] {
        return [
            SettingSection(title: "Fire", controls: [
                .slider(id: "fire.travel", title: "Spread time", \.fire.travel, range: 0.05...1.5, unit: "s"),
                .slider(id: "fire.reach", title: "Flame height", \.fire.reach, range: 0.1...1.5, unit: "×"),
                .slider(id: "fire.trail", title: "Swipe trail", \.fire.trail, range: 0...1, unit: "s"),
                .slider(id: "fire.dwell", title: "Keeps burning", \.fire.dwell, range: 0...1.5, unit: "s"),
                .slider(id: "fire.burnout", title: "Burnout", \.fire.burnout, range: 0.1...2, unit: "s"),
                .slider(id: "fire.hold", title: "Tap hold", \.timing.hold, range: 0...1, unit: "s"),
                .slider(id: "fire.minimumSwipe", title: "Shortest swipe", \.minimumSwipe, range: 0...0.5, unit: "s")
            ])
        ]
    }
}
