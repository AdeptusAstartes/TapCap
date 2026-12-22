//
//  StyleChangeTests.swift
//  TapCap
//
//  Created on 12/22/26.
//

import Foundation
import Testing
@testable import TapCapCore

struct StyleChangeTests {

    @Test func aBuiltInPresetKeepsColorSizeAndEffects() throws {
        let start = try StyleChange(color: "#112233", size: 90, effects: ["neon"]).applied(to: TouchStyle.tuned(kind: .ring), customPresets: [])
        let picked = try StyleChange(preset: "ring.Bold").applied(to: start, customPresets: [])
        #expect(picked.presetName == "Bold")
        #expect(picked.color == "#112233")
        #expect(picked.touchSize == 90)
        #expect(picked.isOn(effect: .neon))
    }

    @Test func everyPresetCanBePickedByItsID() throws {
        for kind in IndicatorKind.allCases {
            for preset in TouchStyle.presets(kind: kind) {
                let picked = try StyleChange(preset: preset.id).applied(to: TouchStyle(), customPresets: [])
                #expect(picked.indicator == kind)
                #expect(picked.presetName == preset.name)
            }
        }
    }

    @Test func aSavedPresetBringsItsOwnColorAndEffects() throws {
        var style = try StyleChange(preset: "ring.Pop", color: "#00FF00", effects: ["glass"]).applied(to: TouchStyle(), customPresets: [])
        style.customPresetID = "an-id"
        let saved = CustomPreset(url: URL(fileURLWithPath: "/Presets/Pop.tapcappreset"), style: style)
        #expect(try StyleChange(preset: "saved.Pop").applied(to: TouchStyle(), customPresets: [saved]) == style)

        // The name alone could be either one.
        #expect(throws: StyleChangeError.self) {
            try StyleChange(preset: "Pop").applied(to: TouchStyle(), customPresets: [saved])
        }
    }

    @Test func effectsAreExactlyTheOnesNamed() throws {
        let both = try StyleChange(effects: ["neon", "ripple"]).applied(to: TouchStyle.tuned(kind: .ring), customPresets: [])
        let one = try StyleChange(effects: ["glass"]).applied(to: both, customPresets: [])
        #expect(Effect.allCases.filter { effect in
            return one.isOn(effect: effect)
        } == [.glass])

        let none = try StyleChange(effects: []).applied(to: one, customPresets: [])
        #expect(none.activeEffects.isEmpty)
    }

    @Test(arguments: [
        StyleChange(preset: "nothing"), StyleChange(color: "orange"), StyleChange(size: 900), StyleChange(effects: ["sparkles"]),
        StyleChange(effects: ["radiant"]), StyleChange(effects: ["ripple", "glass"])
    ])
    func mistakesAreRefused(change: StyleChange) {
        #expect(throws: StyleChangeError.self) {
            try change.applied(to: TouchStyle.tuned(kind: .ring), customPresets: [])
        }
    }
}
