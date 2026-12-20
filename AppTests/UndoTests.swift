//
//  UndoTests.swift
//  TapCap
//
//  Created on 12/20/26.
//

import TapCapCore
import Foundation
import Testing
@testable import TapCap

/// Undo and Redo of what's changed in a project: its settings, its style, and takes moved to the Trash.
@MainActor
@Suite(.serialized)
struct UndoTests {

    // MARK: - Settings
    /// Turning an output on can be undone, and redone, in the file too.
    @Test func anOutputCanBeUndoneAndRedone() async throws {
        let undo = UndoManager()
        let (document, url) = try self.openProject(undo: undo)

        document.set(output: .square, included: true)
        await self.endEvent()
        #expect(undo.undoActionName == "Change Outputs")

        undo.undo()
        #expect(try TapCapFile.load(url: url).settings.outputs == [])
        #expect(document.outputs == [])

        undo.redo()
        #expect(try TapCapFile.load(url: url).settings.outputs == [.square])
        #expect(document.outputs == [.square])
    }

    // MARK: - Style
    /// A style change is saved a moment later, named for what changed, and undoing it puts the old one back.
    @Test func aColorChangeCanBeUndone() async throws {
        let undo = UndoManager()
        let editor = StyleEditorViewModel()
        let (document, url) = try self.openProject(undo: undo, editor: editor)
        let original = editor.style.color

        editor.style.color = "#FF0000"
        try await self.waitForSave()
        #expect(try TapCapFile.load(url: url).settings.style.color == "#FF0000")
        #expect(undo.undoActionName == "Change Color")

        undo.undo()
        #expect(try TapCapFile.load(url: url).settings.style.color == original)
        #expect(editor.style.color == original)

        undo.redo()
        #expect(try TapCapFile.load(url: url).settings.style.color == "#FF0000")
        _ = document
    }

    /// Quick edits, like a slider's drag, are one step to undo.
    @Test func quickStyleEditsAreOneUndo() async throws {
        let undo = UndoManager()
        let editor = StyleEditorViewModel()
        let (document, url) = try self.openProject(undo: undo, editor: editor)
        let original = editor.style.color

        for color in ["#FF0000", "#00FF00", "#0000FF"] {
            editor.style.color = color
        }

        try await self.waitForSave()
        #expect(try TapCapFile.load(url: url).settings.style.color == "#0000FF")

        undo.undo()
        #expect(try TapCapFile.load(url: url).settings.style.color == original)
        #expect(!undo.canUndo)
        _ = document
    }

    // MARK: - History
    /// What was done in one project can't be undone in the next.
    @Test func openingAnotherProjectClearsUndo() async throws {
        let undo = UndoManager()
        let (document, _) = try self.openProject(undo: undo)
        document.set(output: .square, included: true)
        await self.endEvent()
        #expect(undo.canUndo)

        let other = try TestProject()
        try other.addFlow(path: "login.yaml")
        document.open(url: other.url)
        try #require(document.projectSettings).save()
        #expect(!undo.canUndo)
    }

    // MARK: - Takes
    /// Undoing Move to Trash puts the takes back, listed and selected.
    @Test func deletedTakesComeBack() async throws {
        let undo = UndoManager()
        let app = AppViewModel()
        app.undoManager = undo
        let project = try TestProject()
        let flow = try project.addFlow(path: "journey.yaml")
        app.document.open(url: project.url)
        try #require(app.document.projectSettings).save()
        let file = try #require(app.document.file)
        let first = try self.makeTake(file: file, flow: flow, name: "2026-12-17 10.00.00")
        let second = try self.makeTake(file: file, flow: flow, name: "2026-12-17 11.00.00")
        await app.takes.refresh()

        await app.takes.delete(takes: app.takes.takes)
        await self.endEvent()
        #expect(app.takes.takes.isEmpty)
        #expect(undo.undoActionName == "Move 2 Takes to Trash")

        undo.undo()
        try await self.waitUntil {
            return app.takes.takes.count == 2
        }

        #expect(FileManager.default.fileExists(atPath: first.path))
        #expect(FileManager.default.fileExists(atPath: second.path))
        #expect(app.takes.selection == [first.path, second.path])
    }

    // MARK: - Helpers
    /// Opens a project of one flow, set up as the sheet suggests, and returns it with its file. The undo
    /// manager doesn't keep the document, so each test holds on to it.
    private func openProject(undo: UndoManager, editor: StyleEditorViewModel = StyleEditorViewModel()) throws -> (DocumentViewModel, URL) {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        let document = DocumentViewModel(editor: editor)
        document.undoManager = undo
        document.open(url: project.url)
        try #require(document.projectSettings).save()
        return (document, try #require(document.file).url)
    }

    /// Lets the main run loop turn, which ends the event and with it the undo group, as a click's end does.
    private func endEvent() async {
        try? await Task.sleep(for: .milliseconds(50))
    }

    /// Waits past the style's save, which comes 0.4 s after the last edit.
    private func waitForSave() async throws {
        try await Task.sleep(for: .milliseconds(700))
    }

    private func waitUntil(timeout: Duration = .seconds(10), condition: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout

        while !condition() && clock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }

        #expect(condition())
    }

    /// Makes a take of a flow, as `tapcap take` leaves it, without its videos.
    private func makeTake(file: TapCapFile, flow: URL, name: String) throws -> URL {
        let folder = file.picking(flow: flow).takesFolderURL.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let record = """
            {
              "tapCapFile": "\(file.url.path)",
              "tapCapVersion": "development build",
              "device": { "deviceType": "iPhone", "name": "iPhone", "platform": "iOS", "udid": "test" },
              "deviceToolVersion": "27.2",
              "flow": "\(flow.path)",
              "format": 4,
              "passed": true,
              "recordingStart": "2026-12-17T15:00:00.000Z",
              "runner": "maestro",
              "runnerVersion": "2.14.0",
              "scale": 3,
              "touches": []
            }
            """
        try record.write(to: folder.appendingPathComponent(Take.recordFileName), atomically: true, encoding: .utf8)
        return folder
    }
}
