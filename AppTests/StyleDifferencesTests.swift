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

/// What the style editor marks as changed: from the playing take's style, or with no take, from the preset. A take
/// from another style or preset marks only that, and settings are then compared with the preset. Color, size, and
/// effects are compared with a take at every level.
@MainActor
struct StyleDifferencesTests {

    // MARK: - Nothing to mark
    @Test func withNoTakeNothingDiffers() {
        let differences = StyleDifferences(style: Self.preset(kind: .ring, name: "Bold"), reference: nil)
        #expect(!differences.isDifferent)
        #expect(!differences.styleDiffers)
        #expect(!differences.presetDiffers)
        #expect(!differences.colorDiffers)
        #expect(!differences.differs(setting: \.fillOpacity))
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

    // MARK: - Compared with the preset
    @Test func withNoTakeAChangeIsMarkedAgainstThePreset() {
        let preset = Self.preset(kind: .ring, name: "Bold")
        var style = preset
        style.fillOpacity = 0.123
        style.color = "#FF0000"

        let differences = StyleDifferences(style: style, reference: nil)
        #expect(!differences.isDifferent)
        #expect(differences.presetDiffers)
        #expect(differences.differs(setting: \.fillOpacity))
        #expect(!differences.differs(setting: \.outlineWidth))
        #expect(!differences.colorDiffers)
        #expect(differences.original?.fillOpacity == preset.fillOpacity)
    }

    /// A new project's style has no preset name, so it's compared with its kind's own look.
    @Test func aNewProjectsStyleIsComparedWithItsOwnLook() {
        var style = TouchStyle()
        #expect(!StyleDifferences(style: style, reference: nil).presetDiffers)

        style.fillOpacity = 0.123
        let differences = StyleDifferences(style: style, reference: nil)
        #expect(differences.presetDiffers)
        #expect(differences.differs(setting: \.fillOpacity))
        #expect(!differences.differs(setting: \.outlineWidth))
    }

    @Test func withATakeFromAnotherPresetAChangeIsStillMarked() {
        var style = Self.preset(kind: .ring, name: "Bold")
        style.fillOpacity = 0.123

        for reference in [Self.preset(kind: .ring, name: "Outline"), Self.preset(kind: .fire, name: "Trace")] {
            let differences = StyleDifferences(style: style, reference: reference)
            #expect(differences.differs(setting: \.fillOpacity))
            #expect(!differences.differs(setting: \.outlineWidth))
        }
    }

    /// Each preset has its own tuning of each effect, which turning the effect on loads: that isn't a change.
    @Test func turningOnAnEffectMarksNoneOfItsSettings() {
        for kind in IndicatorKind.allCases {
            for preset in TouchStyle.presets(kind: kind) {
                for effect in Effect.offered(by: kind) {
                    let style = Self.preset(kind: kind, name: preset.name).turning(effect: effect, on: true)
                    let differences = StyleDifferences(style: style, reference: nil)
                    #expect(!differences.differs(setting: \.effects), "\(preset.name) with \(effect.title)")
                }
            }
        }
    }

    // MARK: - Color, size, and effects, at every level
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
    @Test func aChangedPresetKeepsItsNameInTheMenu() {
        let editor = StyleEditorViewModel()
        editor.style = Self.preset(kind: .fire, name: "Trace")
        let trace = editor.presetID
        #expect(trace != nil)

        editor.style.fillOpacity = 0.123
        #expect(editor.presetID == trace)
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

    @Test func resettingPutsBackThePresetsValues() {
        let editor = StyleEditorViewModel()
        let preset = Self.preset(kind: .ring, name: "Pop")
        editor.style = preset
        editor.style.color = "#FF0000"
        editor.style.ring.opening.holeSpeed = 7
        editor.style.ring.opening.length = 1

        editor.reset(setting: \.ring.opening.holeSpeed)
        #expect(editor.style.ring.opening.holeSpeed == preset.ring.opening.holeSpeed)
        #expect(editor.style.ring.opening.length == 1)

        editor.resetPreset()
        #expect(editor.style.ring == preset.ring)
        #expect(editor.style.color == "#FF0000")
        #expect(!editor.differences.presetDiffers)
    }

    /// Reset Preset goes back to the preset that's picked as it comes, its color, size, and effects included, and not
    /// to the style's default or the selected take.
    @Test func reloadingAPresetPutsBackEverything() throws {
        #expect(TouchStyle.tuned(kind: .ring).startingPreset?.name != "Pop", "This needs a preset that isn't the default")
        let preset = try #require(TouchStyle.presets(kind: .ring).first { preset in
            return preset.name == "Pop"
        })
        let expected = preset.applied(keeping: preset.style)
        var changed = expected
        changed.color = "#FF0000"
        changed.touchSize = 150
        changed = changed.turning(effect: .neon, on: true)
        changed.ring.opening.holeSpeed = 7
        changed.fillOpacity = 0.123
        let take = changed

        for reference in [nil, take] {
            let editor = StyleEditorViewModel()
            editor.style = changed
            editor.takeStyle = {
                return reference
            }

            editor.reloadPreset()
            #expect(editor.style == expected)
            #expect(editor.style.startingPreset?.name == "Pop")
            #expect(editor.effectsOn.isEmpty)
        }
    }

    // MARK: - The person's own presets
    /// Their presets hold the color, size, and effects too, so with no take those are compared as well.
    @Test func withNoTakeACustomPresetIsComparedWithInFull() throws {
        let (editor, folder) = Self.editorWithOwnPreset()
        defer {
            try? FileManager.default.removeItem(at: folder)
        }

        #expect(editor.customPreset?.name == "Mine")
        #expect(editor.presetID == editor.customPreset?.id)
        #expect(!editor.differences.presetDiffers)
        #expect(!editor.canUpdatePreset)

        editor.style.color = "#00FF00"
        editor.style.fillOpacity = 0.123
        editor.set(effect: .sparks, on: true)
        #expect(editor.differences.presetDiffers)
        #expect(editor.differences.colorDiffers)
        #expect(!editor.differences.sizeDiffers)
        #expect(editor.differences.differs(setting: \.fillOpacity))
        #expect(editor.differences.differs(effects: [.sparks]))
        #expect(editor.canUpdatePreset)

        editor.reset(extra: \.color)
        #expect(editor.style.color == "#FF0000")
        editor.resetPreset()
        #expect(!editor.differences.presetDiffers)
        #expect(!editor.isOn(effect: .sparks))
    }

    /// Their own preset holds the color, size, and effects, so those go back too, whatever the selected take has.
    @Test func reloadingACustomPresetPutsBackEverything() throws {
        let (editor, folder) = Self.editorWithOwnPreset()
        defer {
            try? FileManager.default.removeItem(at: folder)
        }

        let preset = try #require(editor.customPreset)
        editor.style.color = "#00FF00"
        editor.style.touchSize = 90
        editor.style.fillOpacity = 0.123
        editor.set(effect: .sparks, on: true)
        let take = editor.style
        editor.takeStyle = {
            return take
        }

        editor.reloadPreset()
        #expect(editor.style == preset.style)
        #expect(editor.customPreset == preset)
    }

    /// There's something to save once anything a preset holds is changed, the color, size, and effects included.
    @Test func aNewPresetCanBeSavedOnceSomethingHasChanged() {
        let editor = StyleEditorViewModel()

        for kind in IndicatorKind.allCases {
            for preset in TouchStyle.presets(kind: kind) {
                editor.style = Self.preset(kind: kind, name: preset.name)
                #expect(!editor.canSaveNewPreset, "\(preset.name)")
                editor.style.touchSize += 10
                #expect(editor.canSaveNewPreset, "\(preset.name)")
            }
        }
    }

    @Test func updatingAndRenamingACustomPresetKeepsItPicked() {
        let (editor, folder) = Self.editorWithOwnPreset()
        defer {
            try? FileManager.default.removeItem(at: folder)
        }

        let id = editor.customPreset?.id
        editor.style.touchSize = 90
        editor.updatePreset()
        #expect(!editor.canUpdatePreset)
        #expect(editor.customPreset?.style.touchSize == 90)
        #expect(editor.problem(presetName: "mine", renamed: nil) != nil)
        #expect(editor.problem(presetName: "mine", renamed: editor.customPreset) == nil)
        #expect(!editor.isUsable(presetName: "  ", renamed: nil))

        if let preset = editor.customPreset {
            editor.rename(preset: preset, to: "Yours")
        }

        #expect(editor.customPreset?.name == "Yours")
        #expect(editor.style.customPresetID == id)
        #expect(editor.errorMessage == nil)
    }

    /// Without the file, the style is a changed version of the built-in preset it was made from.
    @Test func aCustomPresetThatsGoneFallsBackToTheBuiltInOne() throws {
        let (editor, folder) = Self.editorWithOwnPreset()
        let style = editor.style
        try FileManager.default.removeItem(at: folder)
        editor.refreshPresets()

        #expect(editor.style == style)
        #expect(editor.customPreset == nil)
        #expect(editor.presetID == "ring.Bold")
        #expect(editor.differences.presetDiffers)
    }

    // MARK: - Helpers
    /// An editor with a preset of the person's own, "Mine", picked: Bold in red with a different outline. It's
    /// kept in the folder returned.
    private static func editorWithOwnPreset() -> (StyleEditorViewModel, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-tests-\(UUID().uuidString)")
        let editor = StyleEditorViewModel(presetManager: PresetManager(folder: folder))
        editor.style = Self.preset(kind: .ring, name: "Bold")
        editor.style.color = "#FF0000"
        editor.style.outlineWidth = 0.0456
        editor.saveNewPreset(name: "Mine")
        return (editor, folder)
    }

    /// A style's preset, picked as the menu picks it; the style's own look when no name is given.
    private static func preset(kind: IndicatorKind, name: String?) -> TouchStyle {
        let own = TouchStyle.tuned(kind: kind)
        let preset = TouchStyle.presets(kind: kind).first { preset in
            return preset.name == name
        } ?? own.preset

        return preset?.applied(keeping: own) ?? own
    }
}
