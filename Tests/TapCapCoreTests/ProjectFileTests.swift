//
//  ProjectFileTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import TapCapCore

struct ProjectFileTests {

    private func makeFolder(named names: [String] = []) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-tests-\(UUID().uuidString)").standardizedFileURL

        for name in [""] + names {
            try FileManager.default.createDirectory(at: folder.appendingPathComponent(name), withIntermediateDirectories: true)
        }

        return folder
    }

    private func manager(home: URL) -> ProjectFileManager {
        return ProjectFileManager(stateURL: home.appendingPathComponent("state.json"), home: home)
    }

    private func makeTake(in folder: URL, name: String) throws {
        let take = folder.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: take, withIntermediateDirectories: true)
        try Data().write(to: take.appendingPathComponent("recording.mov"))
    }

    // MARK: - Picking
    @Test func everyTestSharesTheFileAndHasItsOwnTakes() throws {
        let folder = try self.makeFolder()
        let project = folder.appendingPathComponent("App.xcodeproj")
        let takes = folder.appendingPathComponent("takes")
        var file = TapCapFile.makeProject(workspace: folder, runner: .maestro, url: folder.appendingPathComponent("App.tapcap.json"), takesFolder: takes)
        #expect(!file.hasTest)
        #expect(file.takesFolderURL.path == takes.path)
        file.settings.style.touchSize = 77

        let picked = [
            (file.picking(flow: folder.appendingPathComponent("flows/login.yaml")), "flows-login"),
            (file.picking(test: "UITests/LoginTests/testLaunch", scheme: "App", project: project), "LoginTests-testLaunch"),
            (file.picking(test: "UITests/CartTests/testLaunch", scheme: "App", project: project), "CartTests-testLaunch"),
            (file.picking(test: "UITests", scheme: "App", project: project), "UITests"),
            (file.picking(androidTest: "com.example.app.JourneyTest#journey", module: ":app", variant: "debug", project: folder), "JourneyTest-journey"),
            (file.picking(androidTest: "com.example.app.JourneyTest", module: ":app", variant: "debug", project: folder), "JourneyTest")
        ]

        for (picked, name) in picked {
            #expect(picked.hasTest)
            #expect(picked.url == file.url)
            #expect(picked.settings.style.touchSize == 77)
            #expect(picked.takesFolderURL.path == takes.appendingPathComponent(name).path)

            // It can be saved and read again.
            try picked.save()
            #expect(try TapCapFile.load(url: picked.url).settings == picked.settings)

            // Picking something else leaves nothing of this one behind.
            #expect(picked.choosing(runner: .manual).choosing(runner: .maestro).settings == file.settings)
        }
    }

    @Test func theKindOfTestIsRememberedBeforeOneIsPicked() throws {
        let folder = try self.makeFolder()
        let file = TapCapFile.makeProject(workspace: folder, runner: .instrumented, url: folder.appendingPathComponent("App.tapcap.json"), takesFolder: folder)
        try file.save()
        let loaded = try TapCapFile.load(url: file.url)
        #expect(loaded.settings.runner == .instrumented)
        #expect(!loaded.hasTest)

        // Choosing the same kind again keeps the test that was picked; another kind can't have it.
        let picked = file.picking(androidTest: "com.example.app.JourneyTest", module: ":app", variant: "debug", project: folder)
        #expect(picked.choosing(runner: .instrumented) == picked)
        #expect(!picked.choosing(runner: .maestro).hasTest)
    }

    // MARK: - What's in a folder
    @Test func contentsAreFoundWithoutBuildingAnything() throws {
        let folder = try self.makeFolder(named: ["maestro"])
        #expect(ProjectContents.find(in: folder).runners.isEmpty)
        try Data("appId: com.example.app\n---\n- launchApp\n".utf8).write(to: folder.appendingPathComponent("maestro/login.yaml"))
        #expect(ProjectContents.find(in: folder).runners == [.maestro])

        // This repository's own test app has UI tests.
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let manager = XcodeProjectManager()
        #expect(manager.hasUITests(project: repository.appendingPathComponent("TestBed/ios/Gestures.xcodeproj")))
        #expect(ProjectContents.find(in: repository.appendingPathComponent("TestBed/ios")).runners == [.xcuitest])

        // The same project with its UI tests made unit tests isn't offered, and one that can't be read is.
        let project = folder.appendingPathComponent("App.xcodeproj")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        let text = try String(contentsOf: repository.appendingPathComponent("TestBed/ios/Gestures.xcodeproj/project.pbxproj"), encoding: .utf8)
        try Data(text.replacingOccurrences(of: "bundle.ui-testing", with: "bundle.unit-test").utf8).write(to: project.appendingPathComponent("project.pbxproj"))
        #expect(ProjectContents.find(in: folder).runners == [.maestro])
        try Data("damaged".utf8).write(to: project.appendingPathComponent("project.pbxproj"))
        #expect(ProjectContents.find(in: folder).runners == [.maestro, .xcuitest])
    }

    @Test func aSingleFlowOpenedByItselfNeedsNoTakesSubfolder() throws {
        let folder = try self.makeFolder()
        let flow = folder.appendingPathComponent("login.yaml")
        let file = TapCapFile.makeProject(workspace: flow, runner: .maestro, url: folder.appendingPathComponent("login.tapcap.json"), takesFolder: folder.appendingPathComponent("takes"))
        #expect(file.picking(flow: flow).takesFolderURL.lastPathComponent == "takes")
    }

    // MARK: - Paths
    // What's beside the file or below it moves with it, to another Mac too, so its paths are relative.
    @Test func pathsBelowTheFileAreRelative() throws {
        let folder = try self.makeFolder(named: ["maestro"])
        let file = TapCapFile.makeProject(workspace: folder.appendingPathComponent("maestro"), runner: .maestro, url: folder.appendingPathComponent("App.tapcap.json"), takesFolder: folder)
            .picking(flow: folder.appendingPathComponent("maestro/login.yaml"))

        #expect(file.settings.workspace == "maestro")
        #expect(file.settings.flow == "maestro/login.yaml")
        #expect(file.flowURL.path == folder.appendingPathComponent("maestro/login.yaml").path)
    }

    // Anything else has to survive the file being moved on its own, so its path is full.
    @Test func pathsElsewhereAreFull() throws {
        let folder = try self.makeFolder(named: ["repo/maestro", "documents"])
        let file = TapCapFile.makeProject(workspace: folder.appendingPathComponent("repo/maestro"), runner: .maestro, url: folder.appendingPathComponent("documents/App.tapcap.json"), takesFolder: folder)
        #expect(file.settings.workspace == folder.appendingPathComponent("repo/maestro").path)

        // Moved above it, they become relative, and still point to the same place.
        let moved = file.picking(flow: folder.appendingPathComponent("repo/maestro/login.yaml")).moved(to: folder.appendingPathComponent("repo/App.tapcap.json"), takesFolder: folder)
        #expect(moved.settings.workspace == "maestro")
        #expect(moved.settings.flow == "maestro/login.yaml")
        #expect(moved.workspaceURL?.path == file.workspaceURL?.path)
    }

    // A file kept in a repository is shared: a path in the home folder works for whoever opens it, and
    // doesn't carry the author's user name.
    @Test func pathsInTheHomeFolderStartWithTilde() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let file = TapCapFile.makeProject(workspace: home.appendingPathComponent("Code/App"), runner: .maestro,
                                         url: URL(fileURLWithPath: "/tmp/App.tapcap.json"), takesFolder: home.appendingPathComponent("Movies/TapCap/App"))
        #expect(file.settings.workspace == "~/Code/App")
        #expect(file.settings.takesFolder == "~/Movies/TapCap/App")
        #expect(file.workspaceURL?.path == home.appendingPathComponent("Code/App").path)
    }

    // MARK: - Where files are
    @Test func aProjectsFileIsRememberedWhereverItIs() throws {
        let home = try self.makeFolder(named: ["code/flows/sub", "chosen"])
        let manager = self.manager(home: home)
        let project = home.appendingPathComponent("code/flows")
        #expect(manager.file(for: project) == nil)

        let locations = ProjectLocations(settingsFile: home.appendingPathComponent("chosen/Mine.tapcap.json"), takesFolder: home.appendingPathComponent("videos/Mine"))
        let file = try manager.makeFile(project: project, runner: .maestro, locations: locations)
        #expect(manager.file(for: project)?.path == file.url.path)
        #expect(manager.file(containing: project.appendingPathComponent("sub/login.yaml"))?.path == file.url.path)
        #expect(manager.file(containing: home.appendingPathComponent("code/other.yaml")) == nil)

        // The next one is offered the same takes folder. The file goes with its project, so its folder isn't
        // offered again.
        let next = manager.suggestion(name: "Next")
        #expect(next.settingsFile.path == home.appendingPathComponent("Documents/TapCap/Next.tapcap").path)
        #expect(next.takesFolder.path == home.appendingPathComponent("videos/Next").path)

        // Once the file is gone, the project has none.
        try FileManager.default.removeItem(at: file.url)
        #expect(manager.file(for: project) == nil)
    }

    // The file is offered beside what it records, where it can be kept with it; the takes, in Movies.
    @Test func suggestionsGoWithTheProjectAndNeverReuseAName() throws {
        let home = try self.makeFolder(named: ["HikingApp/.git", "HikingApp/maestro", "HikingApp/Trails.xcodeproj", "Movies/TapCap/HikingApp"])
        let manager = self.manager(home: home)

        let flows = manager.suggestion(for: home.appendingPathComponent("HikingApp/maestro"))
        #expect(flows.settingsFile.path == home.appendingPathComponent("HikingApp/maestro/HikingApp-maestro.tapcap").path)
        #expect(flows.takesFolder.path == home.appendingPathComponent("Movies/TapCap/HikingApp-maestro").path)

        // Beside an Xcode project, not inside it.
        let trails = manager.suggestion(for: home.appendingPathComponent("HikingApp/Trails.xcodeproj"))
        #expect(trails.settingsFile.path == home.appendingPathComponent("HikingApp/Trails.tapcap").path)

        // There are takes under this name already.
        #expect(manager.suggestion(for: home.appendingPathComponent("HikingApp")).settingsFile.lastPathComponent == "HikingApp 2.tapcap")

        // With no project, in Documents.
        #expect(manager.suggestion(name: "Demo").settingsFile.path == home.appendingPathComponent("Documents/TapCap/Demo.tapcap").path)
    }

    // MARK: - Moving
    @Test func movingTakesTheFileAndTheTakesAlong() throws {
        let home = try self.makeFolder(named: ["flows"])
        let manager = self.manager(home: home)
        let project = home.appendingPathComponent("flows")
        let file = try manager.makeFile(project: project, runner: .maestro, locations: manager.suggestion(for: project)).picking(flow: project.appendingPathComponent("login.yaml"))
        try file.save()
        try self.makeTake(in: file.takesFolderURL, name: "one")
        try self.makeTake(in: file.takesFolderURL, name: "two")
        try Data().write(to: file.allTakesFolderURL.appendingPathComponent("notes.txt"))
        #expect(manager.takeCount(file: file) == 2)

        let locations = ProjectLocations(settingsFile: home.appendingPathComponent("new/Flows.tapcap.json"), takesFolder: home.appendingPathComponent("new/takes"))
        let moved = try manager.move(file: file, to: locations, movingTakes: true)

        #expect(manager.takeCount(file: moved) == 2)
        #expect(manager.takeCount(file: file) == 0)
        #expect(manager.file(for: project)?.path == locations.settingsFile.path)
        #expect(!FileManager.default.fileExists(atPath: file.url.path))
        #expect(try TapCapFile.load(url: moved.url).flowURL.path == file.flowURL.path)

        // What isn't a take isn't TapCap's to move.
        #expect(FileManager.default.fileExists(atPath: file.allTakesFolderURL.appendingPathComponent("notes.txt").path))
    }

    @Test func takesCanBeLeftBehind() throws {
        let home = try self.makeFolder(named: ["flows"])
        let manager = self.manager(home: home)
        let project = home.appendingPathComponent("flows")
        let file = try manager.makeFile(project: project, runner: .maestro, locations: manager.suggestion(for: project))
        try self.makeTake(in: file.allTakesFolderURL.appendingPathComponent("login"), name: "one")

        let moved = try manager.move(file: file, to: ProjectLocations(settingsFile: file.url, takesFolder: home.appendingPathComponent("elsewhere")), movingTakes: false)
        #expect(FileManager.default.fileExists(atPath: file.url.path))
        #expect(manager.takeCount(file: file) == 1)
        #expect(manager.takeCount(file: moved) == 0)
    }

    // Files from before projects had a type of their own are renamed when opened, and found there after.
    @Test func oldFilesAreRenamed() throws {
        let home = try self.makeFolder(named: ["flows"])
        let manager = self.manager(home: home)
        let project = home.appendingPathComponent("flows")
        let old = try manager.makeFile(project: project, runner: .maestro,
                                       locations: ProjectLocations(settingsFile: home.appendingPathComponent("App.tapcap.json"), takesFolder: home.appendingPathComponent("takes")))

        let renamed = try manager.renamingOldFile(TapCapFile.load(url: old.url))
        #expect(renamed.url.lastPathComponent == "App.tapcap")
        #expect(!FileManager.default.fileExists(atPath: old.url.path))
        #expect(manager.file(for: project)?.lastPathComponent == "App.tapcap")
        #expect(renamed.workspaceURL?.path == project.path)
    }
}
