//
//  TestBedListTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation
import Testing
@testable import TapCap

/// The test beds, opened every way a person can, with exactly what the app should find in them, in the form
/// the left panel shows it (its sections show what these ViewModels decide). No window: the UI tests only
/// check the window is wired up. Listing iOS tests builds them for a booted simulator the first time.
@MainActor
@Suite(.serialized)
struct TestBedListTests {
    /// A copy of the repository's test beds in the test home, which the scheme makes before each run: the app
    /// opening them where they are, often under ~/Desktop, would ask for access to that folder.
    static let repository = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Repository")

    init() {
        Self.useRealAndroidTools()
    }

    // MARK: - TestBed
    @Test func testBedAsksWhichOfItsThreeKinds() throws {
        let sheet = try #require(self.startOpening(project: "TestBed"))
        #expect(sheet.runners == [.maestro, .xcuitest, .instrumented])
    }

    @Test func testBedsFlows() throws {
        let document = try self.open(project: "TestBed", runner: .maestro)
        #expect(Self.lines(document: document) == [
            "Flows in maestro", "journey.yaml", "like.yaml", "scroll.yaml", "failing (1)", "likes-three.yaml", "subflows (1)", "start.yaml"
        ])
    }

    /// TestBed/ios has a workspace beside its project, as CocoaPods makes, so the workspace is listed; and
    /// two schemes, the second skipping the journey. Listing builds the tests the first time.
    @Test func testBedsIOSTests() async throws {
        let document = try self.open(project: "TestBed", runner: .xcuitest)
        try await self.checkIOSTests(document: document, heading: "UI Tests in Gestures.xcworkspace")
    }

    @Test func testBedsAndroidTests() async throws {
        let document = try self.open(project: "TestBed", runner: .instrumented)
        try await self.listAndroidTests(document: document)
        #expect(Self.lines(document: document) == [
            "Android Tests in android", "ComposeJourneyTest/journey", "EspressoTest/gestures", "FailingTest/likesThree", "JourneyTest/journey"
        ])
    }

    // MARK: - One kind, opened by its folder
    @Test func theMaestroFolderAlone() throws {
        #expect(self.startOpening(project: "TestBed/maestro")?.runners == [.maestro])
        let document = try self.open(project: "TestBed/maestro", runner: nil)
        #expect(Self.lines(document: document) == [
            "Flows in maestro", "journey.yaml", "like.yaml", "scroll.yaml", "failing (1)", "likes-three.yaml", "subflows (1)", "start.yaml"
        ])
    }

    @Test func theIOSFolderAlone() async throws {
        #expect(self.startOpening(project: "TestBed/ios")?.runners == [.xcuitest])
        let document = try self.open(project: "TestBed/ios", runner: nil)
        try await self.checkIOSTests(document: document, heading: "UI Tests in Gestures.xcworkspace")
    }

    @Test func anXcodeProjectOpenedDirectly() async throws {
        let document = try self.open(project: "TestBed/ios/Gestures.xcodeproj", runner: nil)
        try await self.checkIOSTests(document: document, heading: "UI Tests in Gestures.xcodeproj")
    }

    @Test func theAndroidFolderAlone() async throws {
        #expect(self.startOpening(project: "TestBed/android")?.runners == [.instrumented])
        let document = try self.open(project: "TestBed/android", runner: nil)
        try await self.listAndroidTests(document: document)
        #expect(Self.lines(document: document) == [
            "Android Tests in android", "ComposeJourneyTest/journey", "EspressoTest/gestures", "FailingTest/likesThree", "JourneyTest/journey"
        ])
    }

    /// maestro-variety's flows are two folders down, deeper than TapCap looks.
    @Test func theTestProjectsFolder() async throws {
        #expect(self.startOpening(project: "TestProjects")?.runners == [.instrumented])
        let document = try self.open(project: "TestProjects", runner: nil)
        #expect(document.androidTests.projects.map(\.name) == ["android-variants"])
    }

    // MARK: - android-variants
    @Test func androidVariants() async throws {
        let document = try self.open(project: "TestProjects/android-variants", runner: nil)
        try await self.listAndroidTests(document: document)
        let project = try #require(document.androidTests.projects.first)
        #expect(Self.lines(document: document) == [
            "Android Tests in android-variants", "Menu: :app", "Menu: freeDebug", "EveryVariantTest/taps", "FreeOnlyTest/taps"
        ])

        document.androidTests.choose(variant: "paidDebug", project: project.url)
        #expect(Self.lines(document: document) == [
            "Android Tests in android-variants", "Menu: :app", "Menu: paidDebug", "EveryVariantTest/taps"
        ])

        document.androidTests.choose(module: ":library", project: project.url)
        try await self.waitForVariants(document: document)
        #expect(Self.lines(document: document) == ["Android Tests in android-variants", "Menu: :library", "TapButtonTest/taps"])
    }

    // MARK: - Two kinds
    @Test(arguments: [
        (["maestro", "ios"], [RunnerKind.maestro, .xcuitest]),
        (["maestro", "android"], [RunnerKind.maestro, .instrumented]),
        (["ios", "android"], [RunnerKind.xcuitest, .instrumented])
    ])
    func twoKinds(parts: [String], kinds: [RunnerKind]) throws {
        let project = try self.combine(parts: parts)
        #expect(self.startOpening(project: project.path)?.runners == kinds)
    }

    /// The kind chosen is the one loaded, and only it.
    @Test func flowsAndAndroidTestsLoadOnlyTheOneChosen() async throws {
        let project = try self.combine(parts: ["maestro", "android"])
        let document = try self.open(project: project.path, runner: .instrumented)
        try await self.listAndroidTests(document: document)
        #expect(document.workspaces.isEmpty)
        #expect(Self.lines(document: document).first == "Android Tests in android")
    }

    // MARK: - Switching kinds
    @Test func switchingBetweenFlowsAndAndroidTests() async throws {
        let document = try self.open(project: "TestBed", runner: .maestro)

        for runner in [RunnerKind.instrumented, .xcuitest, .maestro] {
            document.changeProjectSettings()
            let sheet = try #require(document.projectSettings)
            sheet.runner = runner
            sheet.save()
            #expect(document.runner == runner)
            #expect(document.workspaces.isEmpty == (runner != .maestro))
            #expect(document.uiTests.projects.isEmpty == (runner != .xcuitest))
            #expect(document.androidTests.projects.isEmpty == (runner != .instrumented))
        }
    }

    // MARK: - Maestro's rules
    @Test func maestroVariety() throws {
        let document = try self.open(project: "TestProjects/maestro-variety", runner: nil)
        #expect(Self.lines(document: document) == [
            "Flows in app-flows", "broken.yaml", "checkout.yaml", "login.yaml", "onboarding/welcome.yaml", "helpers/deep (1)", "reset.yaml",
            "Flows in web-flows", "home.yaml"
        ])
    }

    // MARK: - A TapCap file
    @Test func openingATapCapFileOpensItsProjectAndTest() throws {
        let document = try self.open(project: "TestBed", runner: .maestro)
        let scroll = Self.repository.appendingPathComponent("TestBed/maestro/scroll.yaml")
        document.open(flow: scroll)
        let file = try #require(document.file).url
        document.close()

        document.open(url: file)
        #expect(document.flowURL?.path == scroll.path)
        #expect(!document.workspaces.isEmpty)
    }

    // MARK: - Helpers
    /// Starts opening a project from the repository, or a full path, and returns the setup sheet.
    private func startOpening(project: String) -> ProjectSettingsViewModel? {
        Self.forgetProjects()
        let document = DocumentViewModel(editor: StyleEditorViewModel())
        document.open(url: Self.url(project: project))
        return document.projectSettings
    }

    /// Opens a project for the first time, choosing a kind if one is given.
    private func open(project: String, runner: RunnerKind?) throws -> DocumentViewModel {
        Self.forgetProjects()
        let document = DocumentViewModel(editor: StyleEditorViewModel())
        document.open(url: Self.url(project: project))
        let sheet = try #require(document.projectSettings)

        // Each test's settings file is its own.
        sheet.choose(settingsFile: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + TapCapFile.fileExtension))

        if let runner {
            sheet.runner = runner
        }

        sheet.save()
        return document
    }

    /// Every test opens its test bed for the first time: the app forgets the projects other tests opened.
    private static func forgetProjects() {
        try? FileManager.default.removeItem(at: TapCapState.url)
    }

    private static func url(project: String) -> URL {
        return project.hasPrefix("/") ? URL(fileURLWithPath: project) : Self.repository.appendingPathComponent(project)
    }

    /// Copies parts of TestBed into a new folder, to make a project with only those kinds of test.
    private func combine(parts: [String]) throws -> URL {
        let project = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Projects/\(UUID().uuidString)/\(parts.joined(separator: "-"))")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)

        for part in parts {
            try FileManager.default.copyItem(at: Self.repository.appendingPathComponent("TestBed/\(part)"), to: project.appendingPathComponent(part))
        }

        return project
    }

    /// Both schemes' tests. Listing builds them for a booted simulator; with none, the test says so.
    private func checkIOSTests(document: DocumentViewModel, heading: String) async throws {
        let simulator = try await DeviceManager().runningDevices().first { device in
            return device.platform == .iOS
        }
        try #require(simulator != nil, "Boot a simulator: listing iOS tests builds them for one")
        document.uiTests.deviceChanged(udid: simulator?.id)

        try await self.waitForIOSTests(document: document)
        #expect(Self.lines(document: document) == [
            heading, "Menu: Gestures", "All of GesturesUITests", "JourneyUITests/testJourney", "LikeUITests/testLikeTwice"
        ])

        let project = try #require(document.uiTests.projects.first)
        document.uiTests.choose(scheme: "Like", project: project.url)
        try await self.waitForIOSTests(document: document)
        #expect(Self.lines(document: document) == [heading, "Menu: Like", "LikeUITests/testLikeTwice"])

        document.uiTests.choose(scheme: "Like Fails", project: project.url)
        try await self.waitForIOSTests(document: document)
        #expect(Self.lines(document: document) == [heading, "Menu: Like Fails", "FailingUITests/testLikesThree"])
    }

    /// Waits until the chosen scheme's tests are listed, or listing fails.
    private func waitForIOSTests(document: DocumentViewModel) async throws {
        for _ in 0..<3000 {
            let project = document.uiTests.projects.first

            if case .failed(let message) = project?.viewState {
                Issue.record("Listing failed: \(message)")
                return
            }

            if project?.choices != nil {
                return
            }

            try await Task.sleep(for: .milliseconds(100))
        }

        Issue.record("The tests weren't listed in five minutes")
    }

    private func listAndroidTests(document: DocumentViewModel) async throws {
        for project in document.androidTests.projects {
            await document.androidTests.listTests(project: project.url)
        }

        try await self.waitForVariants(document: document)
    }

    /// Waits for Gradle to give the shown module's variants.
    private func waitForVariants(document: DocumentViewModel) async throws {
        for _ in 0..<600 {
            let loading = document.androidTests.projects.contains { project in
                return project.moduleVariants == nil || project.moduleVariants == .loading
            }

            if !loading {
                return
            }

            try await Task.sleep(for: .milliseconds(100))
        }
    }

    /// What the left panel shows, as its sections draw it from these ViewModels, with every folder of flows
    /// open.
    private static func lines(document: DocumentViewModel) -> [String] {
        var lines: [String] = []

        for workspace in document.workspaces {
            lines.append("Flows in \(workspace.name)")
            lines += workspace.flows.map { flow in
                return workspace.relativePath(of: flow)
            }

            for subfolder in workspace.subfolders {
                lines.append("\(subfolder.name) (\(subfolder.flows.count))")
                lines += subfolder.flows.map(\.lastPathComponent)
            }
        }

        for project in document.uiTests.projects {
            lines.append("UI Tests in \(project.name)")

            if project.showsSchemes, let scheme = project.scheme {
                lines.append("Menu: \(scheme)")
            }

            lines += (project.choices ?? []).map(\.title)
        }

        for project in document.androidTests.projects {
            lines.append("Android Tests in \(project.name)")

            if project.showsModules, let module = project.modulePath {
                lines.append("Menu: \(module)")
            }

            if project.showsVariants, let variant = project.variant {
                lines.append("Menu: \(variant)")
            }

            lines += (project.choices ?? []).map(\.title)
        }

        return lines
    }

    /// The app looks for the Android SDK and Gradle's downloads in its home folder, which for these tests
    /// is one of their own: they're pointed at the real ones, as the UI tests do.
    private static func useRealAndroidTools() {
        guard let home = getpwuid(getuid()).map({ record in
            return String(cString: record.pointee.pw_dir)
        }) else {
            return
        }

        if ProcessInfo.processInfo.environment["ANDROID_HOME"] == nil {
            setenv("ANDROID_HOME", home + "/Library/Android/sdk", 1)
        }

        setenv("GRADLE_USER_HOME", home + "/.gradle", 1)
    }
}
