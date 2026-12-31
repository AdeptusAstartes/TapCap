//
//  TakesTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation
import Testing
@testable import TapCap

/// The takes list, which the app gets from the bundled `tapcap` command.
@MainActor
@Suite(.serialized)
struct TakesTests {

    /// A bug we had: takes in a folder reached through a symlink weren't selected when they ended,
    /// because the list gave their real path and the take its path through the link.
    @Test func aTakeBehindASymlinkIsSelectedWhenItEnds() async throws {
        let project = try TestProject()
        let flow = try project.addFlow(path: "journey.yaml")
        let app = AppViewModel()
        let real = project.folder.appendingPathComponent("Real takes")
        let link = project.folder.appendingPathComponent("Takes")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

        let file = try self.open(project: project, takesFolder: link, app: app)
        #expect(app.document.flowURL?.path == flow.path)

        let take = try project.makeTake(file: file, flow: flow)
        await app.takes.takeEnded(folder: take)
        #expect(app.takes.takes.map(\.folder) == [take.path])
        #expect(app.takes.selection == [take.path])
    }

    /// Each flow has its own takes, and only those are listed.
    @Test func takesAreListedOnlyUnderTheirOwnTest() async throws {
        let project = try TestProject()
        let login = try project.addFlow(path: "login.yaml")
        let checkout = try project.addFlow(path: "checkout.yaml")
        let app = AppViewModel()
        _ = try self.open(project: project, takesFolder: nil, app: app)

        app.document.open(flow: login)
        let loginTake = try project.makeTake(file: try #require(app.document.file), flow: login)
        await app.takes.refresh()
        #expect(app.takes.takes.map(\.folder) == [loginTake.path])

        app.document.open(flow: checkout)
        await app.takes.refresh()
        #expect(app.takes.takes.isEmpty)
    }

    /// Deleting a take takes it out of the list and off the disk (to the Trash).
    @Test func deletingATake() async throws {
        let project = try TestProject()
        let flow = try project.addFlow(path: "journey.yaml")
        let app = AppViewModel()
        let file = try self.open(project: project, takesFolder: nil, app: app)
        let take = try project.makeTake(file: file, flow: flow)
        await app.takes.refresh()
        let summary = try #require(app.takes.takes.first)

        await app.takes.delete(takes: [summary])
        #expect(app.takes.takes.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: take.path))
    }

    /// A duplicate is a take of its own, under the original and selected, and deleting it leaves the original.
    @Test func duplicatingATake() async throws {
        let project = try TestProject()
        let flow = try project.addFlow(path: "journey.yaml")
        let app = AppViewModel()
        let file = try self.open(project: project, takesFolder: nil, app: app)
        let take = try project.makeTake(file: file, flow: flow)
        await app.takes.refresh()
        let summary = try #require(app.takes.takes.first)

        await app.takes.duplicate(take: summary)
        await app.takes.duplicate(take: summary)
        #expect(app.takes.takes.map(\.folder) == [take.path, "\(take.path) copy", "\(take.path) copy 2"])
        #expect(app.takes.takes.map(\.copyNumber) == [nil, 1, 2])
        #expect(app.takes.originalTakes.map(\.folder) == [take.path])
        #expect(app.takes.copies(of: summary).map(\.copyNumber) == [1, 2])
        #expect(app.takes.expandedTakes.contains(take.path))
        #expect(app.takes.selection == ["\(take.path) copy 2"])

        await app.takes.deleteSelectedTakes()
        #expect(app.takes.takes.map(\.folder) == [take.path, "\(take.path) copy"])
    }

    /// Selecting one of a take's videos plays that take, with that video.
    @Test func selectingATakesVideoPlaysItsTake() async throws {
        let project = try TestProject()
        let flow = try project.addFlow(path: "journey.yaml")
        let app = AppViewModel()
        let file = try self.open(project: project, takesFolder: nil, app: app)
        let take = try project.makeTake(file: file, flow: flow)
        await app.takes.refresh()
        let summary = try #require(app.takes.takes.first)

        app.takes.selection = [TakesViewModel.selectionID(take: summary, video: .recording)]
        #expect(app.takes.playingID == take.path)
        #expect(app.takes.playingVideo == .recording)
        #expect(app.takes.playingOutput == nil)

        app.takes.selection = [TakesViewModel.selectionID(take: summary, video: .touchOverlay, output: .appStorePreview)]
        #expect(app.takes.playingID == take.path)
        #expect(app.takes.playingVideo == .touchOverlay)
        #expect(app.takes.playingOutput == .appStorePreview)

        // Clicking a size plays its combined video.
        app.takes.selection = [TakesViewModel.selectionID(take: summary, output: .appStorePreview)]
        #expect(app.takes.playingVideo == .combined)
        #expect(app.takes.playingOutput == .appStorePreview)

        // Clicking the take plays the original.
        app.takes.selection = [take.path]
        #expect(app.takes.playingVideo == .combined)
        #expect(app.takes.playingOutput == nil)
    }

    /// Several selected takes go to the Trash together, with the Delete key.
    @Test func deletingSeveralSelectedTakes() async throws {
        let project = try TestProject()
        let flow = try project.addFlow(path: "journey.yaml")
        let app = AppViewModel()
        let file = try self.open(project: project, takesFolder: nil, app: app)
        let first = try project.makeTake(file: file, flow: flow, name: "2026-12-17 10.00.00")
        let second = try project.makeTake(file: file, flow: flow, name: "2026-12-17 11.00.00")
        await app.takes.refresh()
        #expect(app.takes.takes.count == 2)

        app.takes.selection = Set(app.takes.takes.map(\.id))
        await app.takes.deleteSelectedTakes()
        #expect(app.takes.takes.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: first.path))
        #expect(!FileManager.default.fileExists(atPath: second.path))
    }

    // MARK: - Helpers
    /// Sets a project up, with its takes in a folder of the test's choosing, and opens it.
    private func open(project: TestProject, takesFolder: URL?, app: AppViewModel) throws -> TapCapFile {
        app.document.open(url: project.url)
        let sheet = try #require(app.document.projectSettings)
        let url = sheet.locations.settingsFile
        sheet.save()

        if let takesFolder {
            var file = try TapCapFile.load(url: url)
            file.settings.takesFolder = takesFolder.path
            try file.save()
            app.document.open(url: project.url)
        }

        return try app.document.file ?? TapCapFile.load(url: url)
    }
}
