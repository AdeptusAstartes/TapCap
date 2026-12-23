//
//  PresetManagerTests.swift
//  TapCap
//
//  Created on 12/22/26.
//

import Foundation
import Testing
@testable import TapCapCore

final class PresetManagerTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-tests-\(UUID().uuidString)").standardizedFileURL

    private var manager: PresetManager {
        return PresetManager(folder: self.folder.appendingPathComponent("Presets"))
    }

    init() throws {
        try FileManager.default.createDirectory(at: self.folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: self.folder)
    }

    /// Pop, with a setting, the color, the size, and an effect changed.
    private func changedPop() throws -> TouchStyle {
        let pop = try #require(TouchStyle.presets(kind: .ring).first { preset in
            return preset.name == "Pop"
        })

        var style = pop.applied(keeping: TouchStyle()).turning(effect: .neon, on: true)
        style.ring.opening.holeSpeed = 7
        style.color = "#FF0000"
        style.touchSize = 150
        style.effects.neon.enabled = true
        return style
    }

    // MARK: - Saving
    @Test func aSavedPresetComesBackWithEveryValue() throws {
        let style = try self.changedPop()
        #expect(self.manager.presets().isEmpty)

        try _ = self.manager.add(style: style, name: "My Pop")
        let preset = try #require(self.manager.presets().first)
        #expect(preset.name == "My Pop")
        #expect(preset.style.drawsLike(other: style))
        #expect(!preset.id.isEmpty)
        #expect(preset.style.startingPreset?.name == "Pop")
        #expect(preset.matches(style: style))
    }

    @Test func savingNeverReplacesAnother() throws {
        let style = try self.changedPop()
        #expect(try self.manager.add(style: style, name: "Mine").name == "Mine")
        #expect(try self.manager.add(style: TouchStyle(), name: "mine").name == "mine 2")
        #expect(try self.manager.add(style: style, name: "Mine 2").name == "Mine 3")
        #expect(self.manager.presets().count == 3)
        #expect(self.manager.unusedName(like: "Pop", alwaysNumbered: true) == "Pop 2")
        #expect(try self.manager.add(style: style, name: "Red/Blue").name == "Red-Blue")
    }

    @Test func updatingAndRenaming() throws {
        var preset = try self.manager.add(style: try self.changedPop(), name: "Mine")
        let id = preset.id
        preset = try self.manager.update(preset: preset, style: TouchStyle())
        #expect(preset.style.drawsLike(other: TouchStyle()))

        // Only its capitals change, which is the same file to the disk.
        preset = try self.manager.rename(preset: preset, to: "MINE")
        #expect(self.manager.presets().first?.name == "MINE")

        preset = try self.manager.rename(preset: preset, to: "Yours")
        #expect(self.manager.presets() == [preset])
        #expect(preset.id == id)
    }

    // MARK: - Sharing
    @Test func anExportedPresetCanBeImported() throws {
        let style = try self.changedPop()
        let preset = try self.manager.add(style: style, name: "Mine")
        let file = self.folder.appendingPathComponent("Mine.tapcappreset")
        try self.manager.exportPresets(to: self.folder)

        // The same preset isn't added twice, but a different one with its name is.
        #expect(try self.manager.importPreset(from: file) == preset)
        #expect(self.manager.presets().count == 1)

        try _ = self.manager.update(preset: preset, style: TouchStyle())
        let imported = try self.manager.importPreset(from: file)
        #expect(imported.name == "Mine 2")
        #expect(imported.id != preset.id)
        #expect(imported.style.drawsLike(other: style))
        #expect(FileManager.default.fileExists(atPath: file.path))

        // Exporting again replaces nothing: the changed Mine gets a number.
        try self.manager.exportPresets(to: self.folder)
        #expect(PresetManager(folder: self.folder).presets().first?.style.drawsLike(other: style) == true)
        #expect(PresetManager(folder: self.folder).presets().count > 1)
    }

    /// On another Mac, projects still find the preset they use.
    @Test func aPresetKeepsItsIDOnAnotherMac() throws {
        let preset = try self.manager.add(style: try self.changedPop(), name: "Mine")
        try self.manager.exportPresets(to: self.folder)
        let otherMac = PresetManager(folder: self.folder.appendingPathComponent("Other"))
        let imported = try otherMac.importPreset(from: self.folder.appendingPathComponent("Mine.tapcappreset"))
        #expect(imported.id == preset.id)
    }

    /// Every style's presets are exported, not just one's, and arrive as they were.
    @Test func everyPresetArrivesOnAnotherMac() throws {
        for kind in IndicatorKind.allCases {
            var style = TouchStyle.tuned(kind: kind)
            style.color = "#FF0000"
            try _ = self.manager.add(style: style, name: "My \(kind.rawValue)")
        }

        let exported = self.folder.appendingPathComponent("Exported")
        try self.manager.exportPresets(to: exported)
        let otherMac = PresetManager(folder: self.folder.appendingPathComponent("Other"))

        for file in try FileManager.default.contentsOfDirectory(at: exported, includingPropertiesForKeys: nil) {
            try _ = otherMac.importPreset(from: file)
        }

        let presets = self.manager.presets()
        let arrived = otherMac.presets()
        #expect(presets.count == IndicatorKind.allCases.count)
        #expect(arrived.map(\.name) == presets.map(\.name))
        #expect(arrived.map(\.style) == presets.map(\.style))
    }

    /// It has the same ID, so there'd be two of one preset.
    @Test func aCopyMadeInTheFinderIsntListed() throws {
        let preset = try self.manager.add(style: try self.changedPop(), name: "Mine")
        try FileManager.default.copyItem(at: preset.url, to: self.manager.folder.appendingPathComponent("Mine copy.tapcappreset"))
        #expect(self.manager.presets() == [preset])
    }

    @Test func aFileThatCantBeReadIsLeftAlone() throws {
        try FileManager.default.createDirectory(at: self.manager.folder, withIntermediateDirectories: true)
        let broken = self.manager.folder.appendingPathComponent("Broken.tapcappreset")
        try Data("not JSON".utf8).write(to: broken)
        let newer = self.manager.folder.appendingPathComponent("Newer.tapcappreset")
        try Data(#"{ "tapcap": 9999, "style": {} }"#.utf8).write(to: newer)

        #expect(self.manager.presets().isEmpty)
        #expect(throws: TapCapFileError.self) {
            try self.manager.importPreset(from: broken)
        }
        #expect(throws: TapCapFileError.self) {
            try self.manager.importPreset(from: newer)
        }
        #expect(self.manager.unusedName(like: "Broken") == "Broken 2")
    }

    /// Presets are upgraded by the same steps as TapCap files.
    @Test func aPresetFromAnOlderTapCapIsUpgraded() throws {
        try FileManager.default.createDirectory(at: self.manager.folder, withIntermediateDirectories: true)
        try Data(#"{ "tapcap": 1, "style": { "size": 99, "customPresetID": "old" } }"#.utf8).write(to: self.manager.folder.appendingPathComponent("Old.tapcappreset"))
        #expect(self.manager.presets().first?.style.touchSize == 99)
    }

    // MARK: - Comparing
    @Test func aChangeToAnythingItHoldsIsAChange() throws {
        let style = try self.changedPop()
        let preset = try self.manager.add(style: style, name: "Mine")

        var recolored = style
        recolored.color = "#00FF00"
        #expect(!preset.matches(style: recolored))
        #expect(!preset.matches(style: style.turning(effect: .neon, on: false)))
        #expect(!preset.matches(style: style.turning(effect: .sparks, on: true)))

        // Off and on again brings back the preset's own tuning.
        let toggled = style.turning(effect: .neon, on: false).turning(effect: .neon, on: true, tuning: preset.effects)
        #expect(preset.matches(style: toggled))
        let sparksToggled = style.turning(effect: .sparks, on: true).turning(effect: .sparks, on: false)
        #expect(preset.matches(style: sparksToggled))
    }
}
