//
//  CustomPresetTests.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import Foundation
import Testing
@testable import TapCap

/// The presets people save, with the projects that use them. Each test keeps its presets in a folder of its own.
/// What `PresetManager` does with the files is tested in the package.
@MainActor
@Suite(.serialized)
final class CustomPresetTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-tests-\(UUID().uuidString)")

    private var manager: PresetManager {
        return PresetManager(folder: self.folder.appendingPathComponent("Presets"))
    }

    /// Bold with a setting, the color, the size, and an effect changed.
    private var changedBold: TouchStyle {
        var style = Self.builtIn(name: "Bold").applied(keeping: TouchStyle()).turning(effect: .neon, on: true)
        style.color = "#FF0000"
        style.touchSize = 150
        style.outlineWidth = 0.0456
        return style
    }

    deinit {
        try? FileManager.default.removeItem(at: self.folder)
    }

    // MARK: - Opening files
    /// Picking a preset changes the open project's style, so presets and a project aren't taken together.
    @Test func presetsAndAProjectTogetherAreRefused() async throws {
        let file = try self.presetFile(name: "Mine", style: self.changedBold)
        let app = AppViewModel()

        // Its presets are in the test home, not the person's own.
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        try #require(app.styleEditor.presetManager.folder.path.hasPrefix(home))
        try #require(ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] == home)

        let url = try self.openProject(document: app.document)
        let contents = try Data(contentsOf: url)
        let style = app.styleEditor.style
        let presets = app.styleEditor.customPresets
        let other = try TestProject()
        try other.addFlow(path: "login.yaml")

        for urls in [[file, other.url], [other.url, file]] {
            app.styleEditor.errorMessage = nil
            #expect(!app.opened(urls: urls))
            #expect(app.styleEditor.errorMessage != nil)
        }

        try await self.waitForSave()
        #expect(app.document.file?.url == url)
        #expect(app.document.projectSettings == nil)
        #expect(app.styleEditor.style == style)
        #expect(try Data(contentsOf: url) == contents)
        #expect(app.styleEditor.customPresets == presets)
        #expect(app.styleEditor.presetManager.presets() == presets)
    }

    // MARK: - Projects
    /// A project remembers the preset by its ID, so it's still picked after a rename. Without its file the look stays.
    @Test func aReopenedProjectStillHasItsPreset() async throws {
        let editor = StyleEditorViewModel(presetManager: self.manager)
        let document = DocumentViewModel(editor: editor)
        let url = try self.openProject(document: document)
        editor.style = self.changedBold
        editor.saveNewPreset(name: "Mine")
        try await self.waitForSave()
        let style = editor.style

        let reopened = self.reopen(url: url)
        #expect(reopened.style == style)
        #expect(reopened.customPreset?.name == "Mine")
        #expect(!reopened.differences.presetDiffers)
        #expect(!reopened.canUpdatePreset)

        let preset = try #require(reopened.customPreset)
        reopened.rename(preset: preset, to: "Yours")
        #expect(self.reopen(url: url).customPreset?.name == "Yours")

        try FileManager.default.removeItem(at: self.manager.folder)
        let without = self.reopen(url: url)
        #expect(without.style == style)
        #expect(without.customPreset == nil)
        #expect(without.presetID == Self.builtIn(name: "Bold").id)
        _ = document
    }

    /// A project keeps its own copy of the style, so saving changes to a preset changes only the project showing.
    @Test func changingAPresetLeavesOtherProjectsAlone() async throws {
        let editor = StyleEditorViewModel(presetManager: self.manager)
        let document = DocumentViewModel(editor: editor)
        let first = try self.openProject(document: document)
        editor.style = self.changedBold
        editor.saveNewPreset(name: "Mine")
        try await self.waitForSave()
        let style = editor.style
        let contents = try Data(contentsOf: first)

        _ = try self.openProject(document: document)
        editor.presetID = try #require(self.manager.presets().first).id
        editor.style.touchSize = 90
        editor.updatePreset()
        try await self.waitForSave()
        #expect(self.manager.presets().first?.style.touchSize == 90)

        #expect(try Data(contentsOf: first) == contents)
        #expect(self.reopen(url: first).style == style)
        _ = document
    }

    // MARK: - Undo
    /// Undoing an import puts the project's style back. The preset was still added, so it stays in the list.
    @Test func importingAPresetCanBeUndone() async throws {
        let file = try self.presetFile(name: "Mine", style: self.changedBold)
        let undo = UndoManager()
        let editor = StyleEditorViewModel(presetManager: self.manager)
        let document = DocumentViewModel(editor: editor)
        document.undoManager = undo
        let url = try self.openProject(document: document)
        let original = editor.style

        editor.importPresets(from: [file])
        try await self.waitForSave()
        let imported = editor.style
        #expect(editor.customPreset?.name == "Mine")
        #expect(try TapCapFile.load(url: url).settings.style == imported)

        undo.undo()
        #expect(editor.style == original)
        #expect(try TapCapFile.load(url: url).settings.style == original)
        #expect(editor.customPreset == nil)
        #expect(editor.customPresets.map(\.name) == ["Mine"])

        undo.redo()
        #expect(editor.style == imported)
        #expect(try TapCapFile.load(url: url).settings.style == imported)
        #expect(editor.customPreset?.name == "Mine")
        _ = document
    }

    /// Undoing the save of a new preset keeps the look, and the preset, but it's no longer the one picked.
    ///
    /// The app's run loop ends an undo step after each event, but not inside a test runner's own run loop, where both
    /// changes would be one step. So this test begins and ends each step itself.
    @Test func savingANewPresetCanBeUndone() async throws {
        let undo = UndoManager()
        undo.groupsByEvent = false
        let editor = StyleEditorViewModel(presetManager: self.manager)
        let document = DocumentViewModel(editor: editor)
        document.undoManager = undo
        let url = try self.openProject(document: document)

        undo.beginUndoGrouping()
        editor.style = self.changedBold
        try await self.waitForSave()
        undo.endUndoGrouping()

        undo.beginUndoGrouping()
        editor.saveNewPreset(name: "Mine")
        try await self.waitForSave()
        undo.endUndoGrouping()
        #expect(editor.customPreset?.name == "Mine")

        undo.undo()
        #expect(editor.style == self.changedBold)
        #expect(try TapCapFile.load(url: url).settings.style == self.changedBold)
        #expect(editor.customPreset == nil)
        #expect(editor.customPresets.map(\.name) == ["Mine"])

        undo.redo()
        #expect(editor.customPreset?.name == "Mine")
        _ = document
    }

    // MARK: - Importing
    @Test func aFileThatCantBeReadDoesntStopTheOthers() throws {
        let good = try self.presetFile(name: "Mine", style: self.changedBold)
        let broken = self.folder.appendingPathComponent("Broken.tapcappreset")
        try Data("not JSON".utf8).write(to: broken)
        let editor = StyleEditorViewModel(presetManager: self.manager)
        let original = editor.style

        editor.importPresets(from: [broken])
        #expect(editor.errorMessage != nil)
        #expect(editor.style == original)
        #expect(editor.customPresets.isEmpty)

        editor.errorMessage = nil
        editor.importPresets(from: [broken, good])
        #expect(editor.errorMessage != nil)
        #expect(editor.customPresets.map(\.name) == ["Mine"])
        #expect(editor.customPreset?.name == "Mine")
        #expect(editor.style.drawsLike(other: self.changedBold))
    }

    // MARK: - Picking
    /// The person's own preset brings its color, size, and effects. A built-in one leaves them as they are.
    @Test func pickingAPresetLoadsWhatItHolds() throws {
        let preset = try self.manager.add(style: self.changedBold, name: "Mine")
        let editor = StyleEditorViewModel(presetManager: self.manager)
        #expect(!editor.style.drawsLike(other: self.changedBold))

        editor.presetID = preset.id
        #expect(editor.style == preset.style)
        #expect(editor.presetID == preset.id)

        let outline = Self.builtIn(name: "Outline")
        editor.presetID = outline.id
        #expect(editor.presetID == outline.id)
        #expect(editor.customPreset == nil)
        #expect(editor.style.customPresetID.isEmpty)
        #expect(outline.matches(style: editor.style))
        #expect(editor.style.color == "#FF0000")
        #expect(editor.style.touchSize == 150)
        #expect(editor.effectsOn == [.neon])
    }

    // MARK: - Deleting
    /// Deleting the preset that's picked keeps the look, as a changed version of the built-in one. Deleting another
    /// changes nothing showing. The files go to the real Trash, so their names say where they're from.
    @Test func deletingAPresetKeepsTheLook() async throws {
        let picked = try self.manager.add(style: self.changedBold, name: "TapCap Test Picked")
        let other = try self.manager.add(style: TouchStyle(), name: "TapCap Test Other")
        let editor = StyleEditorViewModel(presetManager: self.manager)
        let document = DocumentViewModel(editor: editor)
        let url = try self.openProject(document: document)
        editor.presetID = picked.id

        editor.delete(preset: other)
        #expect(editor.errorMessage == nil)
        #expect(editor.customPresets == [picked])
        #expect(editor.style == picked.style)
        #expect(!FileManager.default.fileExists(atPath: other.url.path))

        editor.delete(preset: picked)
        #expect(editor.errorMessage == nil)
        #expect(editor.customPresets.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: picked.url.path))
        #expect(editor.style == self.changedBold)
        #expect(editor.presetID == Self.builtIn(name: "Bold").id)
        #expect(editor.differences.presetDiffers)

        try await self.waitForSave()
        #expect(try TapCapFile.load(url: url).settings.style == self.changedBold)
        _ = document
    }

    // MARK: - Compared with a take
    @Test func aStyleIsComparedWithATakeMadeWithAPreset() throws {
        let preset = try self.manager.add(style: self.changedBold, name: "Mine")
        let editor = StyleEditorViewModel(presetManager: self.manager)
        editor.presetID = preset.id
        editor.takeStyle = {
            return preset.style
        }

        #expect(!editor.differences.isDifferent)
        #expect(!editor.differences.presetDiffers)

        editor.style.fillOpacity = 0.123
        #expect(editor.differences.isDifferent)
        #expect(!editor.differences.presetDiffers)
        #expect(!editor.differences.colorDiffers)
        #expect(!editor.differences.sizeDiffers)
        #expect(!editor.differences.differs(effects: Effect.allCases))
        #expect(editor.differences.differs(setting: \.fillOpacity))
        #expect(!editor.differences.differs(setting: \.outlineWidth))

        // A take from another preset, in the same color, size, and effects.
        editor.style = preset.style
        editor.takeStyle = {
            return Self.builtIn(name: "Outline").applied(keeping: preset.style)
        }

        #expect(editor.differences.presetDiffers)
        #expect(!editor.differences.styleDiffers)
        #expect(!editor.differences.colorDiffers)
        #expect(!editor.differences.sizeDiffers)
        #expect(!editor.differences.differs(effects: Effect.allCases))
        #expect(!editor.differences.differs(setting: \.fillOpacity))
        #expect(!editor.differences.differs(setting: \.outlineWidth))
    }

    // MARK: - Helpers
    private static func builtIn(name: String) -> any StylePreset {
        guard let preset = TouchStyle.presets(kind: .ring).first(where: { preset in
            return preset.name == name
        }) else {
            preconditionFailure("Ring has no preset named \(name)")
        }

        return preset
    }

    /// A preset's file, outside the presets folder, as someone would be sent it.
    private func presetFile(name: String, style: TouchStyle) throws -> URL {
        return try PresetManager(folder: self.folder.appendingPathComponent("Sent")).add(style: style, name: name).url
    }

    /// Sets up a new project of one flow, as the sheet suggests, and returns its file. The editor and the undo
    /// manager don't keep the document, so each test holds on to it.
    private func openProject(document: DocumentViewModel) throws -> URL {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        document.open(url: project.url)
        try #require(document.projectSettings).save()
        return try #require(document.file).url
    }

    /// The editor after TapCap is opened again with a project.
    private func reopen(url: URL) -> StyleEditorViewModel {
        let editor = StyleEditorViewModel(presetManager: self.manager)
        DocumentViewModel(editor: editor).open(url: url)
        return editor
    }

    /// Waits past the style's save, which comes 0.4 s after the last edit.
    private func waitForSave() async throws {
        try await Task.sleep(for: .milliseconds(700))
    }
}
