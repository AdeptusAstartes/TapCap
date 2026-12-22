//
//  StyleDifferencesTests.swift
//  TapCap
//
//  Created on 12/20/26.
//

import TapCapCore
import Foundation
import Testing
@testable import TapCap

/// What the style editor marks as different from the playing take's style: only the highest level that
/// differs (the style, else the preset, else each setting), plus color, size and effects at every level.
@MainActor
struct StyleDifferencesTests {

    // MARK: - Nothing to mark
    @Test func withNoTakeNothingDiffers() {
        let differences = StyleDifferences(style: Self.preset(kind: .ring, name: "Bold"), reference: nil)
        #expect(!differences.isDifferent)
        #expect(!differences.styleDiffers)
        #expect(!differences.colorDiffers)
    }

    /// Where a style came from isn't part of how it looks.
    @Test func thePresetNameAloneIsNoDifference() {
        let style = Self.preset(kind: .ring, name: "Bold")
        var renamed = style
        renamed.presetName = "Outline"

        let differences = StyleDifferences(style: style, reference: renamed)
        #expect(!differences.isDifferent)
    }

    // MARK: - The highest level that differs
    @Test func anotherStyleMarksOnlyTheStyle() {
        let differences = StyleDifferences(style: Self.preset(kind: .fire, name: "Trace"), reference: Self.preset(kind: .ring, name: "Bold"))
        #expect(differences.isDifferent)
        #expect(differences.styleDiffers)
        #expect(!differences.presetDiffers)
        #expect(!differences.differs(setting: \.fillOpacity))
        #expect(!differences.differs(setting: \.outlineWidth))
        #expect(!differences.differs(setting: \.timing))
    }

    @Test func anotherPresetMarksOnlyThePreset() {
        let style = Self.preset(kind: .ring, name: "Bold")
        let reference = Self.preset(kind: .ring, name: "Outline")
        #expect(style != reference, "Bold and Outline should look different")

        let differences = StyleDifferences(style: style, reference: reference)
        #expect(differences.isDifferent)
        #expect(!differences.styleDiffers)
        #expect(differences.presetDiffers)
        #expect(!differences.differs(setting: \.fillOpacity))
        #expect(!differences.differs(setting: \.outlineWidth))
        #expect(!differences.differs(setting: \.timing))
    }

    @Test func aTweakedPresetMarksOnlyWhatChanged() {
        let reference = Self.preset(kind: .ring, name: "Bold")
        var style = reference
        style.fillOpacity = 0.123

        let differences = StyleDifferences(style: style, reference: reference)
        #expect(differences.isDifferent)
        #expect(!differences.styleDiffers)
        #expect(!differences.presetDiffers)
        #expect(differences.differs(setting: \.fillOpacity))
        #expect(!differences.differs(setting: \.outlineWidth))
        #expect(!differences.differs(setting: \.timing))
    }

    /// A style whose preset isn't known (from an older file) is compared setting by setting.
    @Test func aStyleOfUnknownPresetIsComparedSettingBySetting() {
        var reference = Self.preset(kind: .ring, name: "Bold")
        reference.presetName = ""
        reference.outlineWidth = 0.0456
        var style = reference
        style.fillOpacity = 0.123
        #expect(reference.basePreset == nil)

        let differences = StyleDifferences(style: style, reference: reference)
        #expect(!differences.presetDiffers)
        #expect(differences.differs(setting: \.fillOpacity))
        #expect(!differences.differs(setting: \.outlineWidth))
    }

    // MARK: - Color, size and effects, at every level
    @Test func colorSizeAndEffectsAreMarkedAtEveryLevel() {
        let levels: [(style: TouchStyle, reference: TouchStyle)] = [
            (Self.preset(kind: .disc, name: nil), Self.preset(kind: .ring, name: "Bold")),
            (Self.preset(kind: .ring, name: "Outline"), Self.preset(kind: .ring, name: "Bold")),
            (Self.preset(kind: .ring, name: "Bold"), Self.preset(kind: .ring, name: "Bold"))
        ]

        for (base, reference) in levels {
            var style = base
            style.color = "#FF0000"
            style.touchSize = reference.touchSize + 20
            style.effects.ripple.enabled = !reference.isOn(effect: .ripple)

            let differences = StyleDifferences(style: style, reference: reference)
            #expect(differences.colorDiffers, "\(style.indicator) \(style.presetName)")
            #expect(differences.sizeDiffers, "\(style.indicator) \(style.presetName)")
            #expect(differences.differs(effects: [.ripple]), "\(style.indicator) \(style.presetName)")
            #expect(!differences.differs(effects: [.glass]), "\(style.indicator) \(style.presetName)")
        }
    }

    // MARK: - The preset menu
    @Test func aTweakedPresetIsCalledCustomWithItsName() {
        let editor = StyleEditorViewModel()
        var style = Self.preset(kind: .fire, name: "Trace")
        style.fillOpacity = 0.123
        editor.style = style
        #expect(editor.customPresetTitle == "Trace (Custom)")

        style.presetName = ""
        editor.style = style
        #expect(editor.customPresetTitle == "Custom")
    }

    /// The panel compares with whatever take is playing.
    @Test func theEditorComparesWithThePlayingTake() {
        let editor = StyleEditorViewModel()
        editor.style = Self.preset(kind: .ring, name: "Bold")
        #expect(!editor.differences.isDifferent)

        editor.takeStyle = {
            return Self.preset(kind: .ring, name: "Outline")
        }

        #expect(editor.differences.presetDiffers)
    }

    // MARK: - Helpers
    /// A style's preset, picked as the menu picks it; the style's own look when no name is given.
    private static func preset(kind: IndicatorKind, name: String?) -> TouchStyle {
        let own = TouchStyle.tuned(kind: kind)
        let preset = TouchStyle.presets(kind: kind).first { preset in
            return preset.name == name
        } ?? own.preset

        return preset?.applied(keeping: own) ?? own
    }
}
