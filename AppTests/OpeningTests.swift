//
//  OpeningTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation
import Testing
@testable import TapCap

/// Opening projects the way the File menu and the start screen do. The setup sheet isn't shown: its
/// ViewModel is answered directly.
@MainActor
@Suite(.serialized)
struct OpeningTests {

    @Test func aNewProjectIsSetUpFirst() throws {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        try project.addFlow(path: "checkout.yaml")
        let document = self.makeDocument()

        document.open(url: project.url)
        let sheet = try #require(document.projectSettings)
        #expect(sheet.purpose == .newProject(project.url, ProjectContents.find(in: project.url)))
        #expect(document.viewState == .none)

        sheet.save()
        #expect(document.projectSettings == nil)
        #expect(document.viewState == .choosingFlow(workspace: project.name))
        #expect(FileManager.default.fileExists(atPath: sheet.locations.settingsFile.path))
    }

    @Test func cancellingTheSetupOpensNothingAndAsksAgainNextTime() throws {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        try project.addFlow(path: "checkout.yaml")
        let document = self.makeDocument()

        document.open(url: project.url)
        try #require(document.projectSettings).cancel()
        #expect(document.projectSettings == nil)
        #expect(document.viewState == .none)

        document.open(url: project.url)
        #expect(document.projectSettings != nil)
    }

    @Test func aKnownProjectOpensWithoutAsking() throws {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        try project.addFlow(path: "checkout.yaml")
        try self.setUp(project: project)

        let document = self.makeDocument()
        document.open(url: project.url)
        #expect(document.projectSettings == nil)
        #expect(document.viewState == .choosingFlow(workspace: project.name))
    }

    /// The settings file deleted outside TapCap: the project is set up again rather than failing.
    @Test func aProjectWhoseSettingsFileIsGoneIsSetUpAgain() throws {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        try project.addFlow(path: "checkout.yaml")
        let file = try self.setUp(project: project)
        try FileManager.default.removeItem(at: file)

        let document = self.makeDocument()
        document.open(url: project.url)
        #expect(document.projectSettings != nil)
    }

    @Test func theOnlyFlowInAFolderIsPickedByItself() throws {
        let project = try TestProject()
        let flow = try project.addFlow(path: "journey.yaml")
        let document = try self.setUp(project: project, document: self.makeDocument())

        #expect(document.viewState == .open(name: project.name))
        #expect(document.flowURL?.path == flow.path)
    }

    @Test func theFlowPickedLastIsOpenAfterARelaunch() throws {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        let checkout = try project.addFlow(path: "flows/checkout.yaml")
        let document = try self.setUp(project: project, document: self.makeDocument())
        document.open(flow: checkout)
        document.saveNow()

        let relaunched = self.makeDocument()
        relaunched.openLast()
        #expect(relaunched.flowURL?.path == checkout.path)
    }

    /// A flow's own TapCap file, from before projects had one, still opens.
    @Test func anOldTapCapFileBesideAFlowStillOpens() throws {
        let project = try TestProject()
        let flow = try project.addFlow(path: "journey.yaml")
        var settings = TapCapSettings()
        settings.flow = flow.lastPathComponent
        try TapCapFile(url: TapCapFile.url(forFlow: flow), settings: settings).save()

        let document = self.makeDocument()
        document.open(url: flow)
        #expect(document.projectSettings == nil)
        #expect(document.flowURL?.path == flow.path)
    }

    // MARK: - The kind of test
    @Test func aProjectWithOneKindOfTestHasNothingToChoose() throws {
        let project = try TestProject()
        try project.addFlow(path: "journey.yaml")

        let document = self.makeDocument()
        document.open(url: project.url)
        #expect(try #require(document.projectSettings).runners == [.maestro])
    }

    /// Only the kind chosen is loaded: listing another kind can mean building it.
    @Test func aProjectWithTwoKindsAsksAndLoadsOnlyTheOneChosen() throws {
        let project = try TestProject()
        try project.addFlow(path: "maestro/login.yaml")
        try project.addFlow(path: "maestro/checkout.yaml")
        try project.addAndroidProject()

        let document = self.makeDocument()
        document.open(url: project.url)
        let sheet = try #require(document.projectSettings)
        #expect(sheet.runners == [.maestro, .instrumented])
        #expect(sheet.runner == .maestro)

        sheet.save()
        #expect(document.runner == .maestro)
        #expect(!document.workspaces.isEmpty)
        #expect(document.androidTests.projects.isEmpty)
    }

    /// Project Settings changes the kind, and that's what's loaded next time too.
    @Test func theKindCanBeChangedInProjectSettings() throws {
        let project = try TestProject()
        try project.addFlow(path: "maestro/login.yaml")
        try project.addFlow(path: "maestro/checkout.yaml")
        try project.addAndroidProject()
        let document = try self.setUp(project: project, document: self.makeDocument())

        document.changeProjectSettings()
        let sheet = try #require(document.projectSettings)
        sheet.runner = .instrumented
        sheet.save()
        #expect(document.runner == .instrumented)
        #expect(document.workspaces.isEmpty)

        let relaunched = self.makeDocument()
        relaunched.openLast()
        #expect(relaunched.runner == .instrumented)
    }

    // MARK: - One style
    @Test func everyTestInAProjectHasTheSameStyle() throws {
        let project = try TestProject()
        let login = try project.addFlow(path: "login.yaml")
        let checkout = try project.addFlow(path: "checkout.yaml")
        let editor = StyleEditorViewModel()
        let document = try self.setUp(project: project, document: DocumentViewModel(editor: editor))

        document.open(flow: login)
        editor.select(kind: .fire)
        document.saveNow()
        document.open(flow: checkout)
        #expect(editor.style.indicator == .fire)
        #expect(document.file?.settings.style.indicator == .fire)
    }

    // MARK: - Moving
    /// Project Settings moves the settings file, and the project still finds it.
    @Test func theSettingsFileCanBeMoved() throws {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        try project.addFlow(path: "checkout.yaml")
        let document = try self.setUp(project: project, document: self.makeDocument())
        let moved = project.folder.appendingPathComponent("Elsewhere/Settings" + TapCapFile.fileExtension)
        try FileManager.default.createDirectory(at: moved.deletingLastPathComponent(), withIntermediateDirectories: true)

        document.changeProjectSettings()
        let sheet = try #require(document.projectSettings)
        let old = sheet.locations.settingsFile
        sheet.choose(settingsFile: moved)
        sheet.save()
        #expect(FileManager.default.fileExists(atPath: moved.path))
        #expect(!FileManager.default.fileExists(atPath: old.path))

        let reopened = self.makeDocument()
        reopened.open(url: project.url)
        #expect(reopened.projectSettings == nil)
        #expect(reopened.viewState == .choosingFlow(workspace: "Settings"))
    }

    /// A name typed without TapCap's ending gets it, so TapCap still knows the file.
    @Test func aSettingsFileNameGetsTapCapsEnding() throws {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        let document = self.makeDocument()
        document.open(url: project.url)
        let sheet = try #require(document.projectSettings)

        sheet.choose(settingsFile: project.folder.appendingPathComponent("Mine"))
        #expect(sheet.locations.settingsFile.lastPathComponent == "Mine" + TapCapFile.fileExtension)
    }

    /// Moving the takes folder asks whether the takes go too, and they do when the answer is yes.
    @Test func movingTheTakesFolderAsksAndMovesTheTakes() throws {
        let project = try TestProject()
        let flow = try project.addFlow(path: "login.yaml")
        try project.addFlow(path: "checkout.yaml")
        let document = try self.setUp(project: project, document: self.makeDocument())
        document.open(flow: flow)
        let file = try #require(document.file)
        let take = file.takesFolderURL.appendingPathComponent("2026-12-17 10.00.00")
        let recording = Take.videoFolder(take: take, output: nil).appendingPathComponent(TakeVideo.recording.fileName)
        try FileManager.default.createDirectory(at: recording.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: recording)
        let newFolder = project.folder.appendingPathComponent("New takes")

        document.changeProjectSettings()
        let sheet = try #require(document.projectSettings)
        sheet.choose(takesFolder: newFolder)
        sheet.save()
        #expect(sheet.isAskingToMoveTakes)
        #expect(sheet.takeCount == 1)

        sheet.change(movingTakes: true)
        let movedTake = try #require(document.file).takesFolderURL.appendingPathComponent("2026-12-17 10.00.00")
        let moved = Take.videoFolder(take: movedTake, output: nil).appendingPathComponent(TakeVideo.recording.fileName)
        #expect(moved.path.hasPrefix(newFolder.path))
        #expect(FileManager.default.fileExists(atPath: moved.path))
        #expect(!FileManager.default.fileExists(atPath: take.path))
    }

    // MARK: - Outputs
    /// The outputs chosen when a project is set up are saved in its TapCap file, in the order they're listed.
    @Test func theOutputsChosenInTheSetupAreSaved() throws {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        try project.addFlow(path: "checkout.yaml")
        let document = self.makeDocument()

        document.open(url: project.url)
        let sheet = try #require(document.projectSettings)
        sheet.outputs = [.widescreen, .appStorePreview]
        sheet.save()
        #expect(try TapCapFile.load(url: sheet.locations.settingsFile).settings.outputs == [.appStorePreview, .widescreen])
        #expect(document.outputs == [.appStorePreview, .widescreen])
    }

    /// Turning an output on or off saves it at once, and the toolbar's summary follows.
    @Test func turningAnOutputOnOrOffSavesIt() throws {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        try project.addFlow(path: "checkout.yaml")
        let settingsFile = try self.setUp(project: project)
        let document = self.makeDocument()
        document.open(url: project.url)
        #expect(document.outputsSummary(platform: nil) == "Outputs: Original")

        document.set(output: .square, included: true)
        #expect(try TapCapFile.load(url: settingsFile).settings.outputs == [.square])
        #expect(document.outputsSummary(platform: nil) == "Outputs: Original, Square")

        document.set(output: .appStorePreview, included: true)
        #expect(try TapCapFile.load(url: settingsFile).settings.outputs == [.appStorePreview, .square])
        #expect(document.outputsSummary(platform: nil) == "Outputs: Original + 2 more")

        document.set(output: .square, included: false)
        #expect(try TapCapFile.load(url: settingsFile).settings.outputs == [.appStorePreview])
        #expect(document.outputsSummary(platform: nil) == "Outputs: Original, App Store")
    }

    /// The summary names only what a take on the chosen device makes. The file keeps what was picked.
    @Test func theSummaryLeavesOutWhatThePlatformDoesntMake() throws {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        let settingsFile = try self.setUp(project: project)
        let document = self.makeDocument()
        document.open(url: project.url)

        document.set(output: .appStorePreview, included: true)
        #expect(document.outputsSummary(platform: .iOS) == "Outputs: Original, App Store")
        #expect(document.outputsSummary(platform: .android) == "Outputs: Original")

        document.set(output: .square, included: true)
        #expect(document.outputsSummary(platform: .iOS) == "Outputs: Original + 2 more")
        #expect(document.outputsSummary(platform: .android) == "Outputs: Original, Square")
        #expect(try TapCapFile.load(url: settingsFile).settings.outputs == [.appStorePreview, .square])
    }

    // MARK: - Closing and recent projects
    /// Close Project leaves nothing open, and the project is first in Recent Projects, which reopens it.
    @Test func aClosedProjectIsInRecentProjects() throws {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        try project.addFlow(path: "checkout.yaml")
        let document = try self.setUp(project: project, document: self.makeDocument())

        document.close()
        #expect(document.viewState == .none)
        #expect(document.workspaces.isEmpty)
        let recent = try #require(document.recentPlaces.first)
        #expect(recent.standardizedFileURL.path == project.url.standardizedFileURL.path)

        document.open(url: recent)
        #expect(document.viewState == .choosingFlow(workspace: project.name))
    }

    /// A flow opened by itself is picked, with no list of others.
    @Test func aSingleFlowOpensByItself() throws {
        let project = try TestProject()
        let flow = try project.addFlow(path: "login.yaml")
        try project.addFlow(path: "checkout.yaml")
        let document = self.makeDocument()

        document.open(url: flow)
        try document.projectSettings?.save()
        #expect(document.flowURL?.path == flow.path)
        #expect(document.workspaces.isEmpty)
    }

    /// "Leave Them" moves the takes folder but not the takes.
    @Test func leavingTheTakesBehind() throws {
        let project = try TestProject()
        let flow = try project.addFlow(path: "login.yaml")
        try project.addFlow(path: "checkout.yaml")
        let document = try self.setUp(project: project, document: self.makeDocument())
        document.open(flow: flow)
        let take = try #require(document.file).takesFolderURL.appendingPathComponent("2026-12-17 10.00.00")
        let recording = Take.videoFolder(take: take, output: nil).appendingPathComponent(TakeVideo.recording.fileName)
        try FileManager.default.createDirectory(at: recording.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: recording)
        let newFolder = project.folder.appendingPathComponent("New takes")

        document.changeProjectSettings()
        let sheet = try #require(document.projectSettings)
        sheet.choose(takesFolder: newFolder)
        sheet.save()
        #expect(sheet.isAskingToMoveTakes)

        sheet.change(movingTakes: false)
        #expect(FileManager.default.fileExists(atPath: take.path))
        #expect(try #require(document.file).takesFolderURL.path.hasPrefix(newFolder.path))
    }

    // MARK: - Helpers
    private func makeDocument() -> DocumentViewModel {
        return DocumentViewModel(editor: StyleEditorViewModel())
    }

    /// Opens a project for the first time and accepts the setup sheet as it is.
    @discardableResult
    private func setUp(project: TestProject, document: DocumentViewModel) throws -> DocumentViewModel {
        document.open(url: project.url)
        try #require(document.projectSettings).save()
        return document
    }

    /// Sets a project up, and returns where its settings file went.
    @discardableResult
    private func setUp(project: TestProject) throws -> URL {
        let document = self.makeDocument()
        document.open(url: project.url)
        let sheet = try #require(document.projectSettings)
        let file = sheet.locations.settingsFile
        sheet.save()
        return file
    }
}
