//
//  TestBedListTests.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import Foundation
import Testing
@testable import Adept

/// The fast half of the UI tests' `TestBedTests`: the same test beds, opened the same ways, with the same
/// lists expected, but through the ViewModels the window shows, without the window. iOS tests are only
/// found here, not listed: listing them builds them, which the UI tests do.
@MainActor
@Suite(.serialized)
struct TestBedListTests {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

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
            "Flows in maestro", "journey.yaml", "like.yaml", "scroll.yaml", "subflows (1)", "start.yaml"
        ])
    }

    @Test func testBedsIOSProjectIsItsWorkspace() throws {
        let document = try self.open(project: "TestBed", runner: .xcuitest)
        #expect(document.uiTests.projects.map(\.url.lastPathComponent) == ["Gestures.xcworkspace"])
    }

    @Test func testBedsAndroidTests() async throws {
        let document = try self.open(project: "TestBed", runner: .instrumented)
        try await self.listAndroidTests(document: document)
        #expect(Self.lines(document: document) == [
            "Android Tests in android", "ComposeJourneyTest/journey", "EspressoTest/gestures", "JourneyTest/journey"
        ])
    }

    // MARK: - One kind, opened by its folder
    @Test func theMaestroFolderAlone() throws {
        #expect(self.startOpening(project: "TestBed/maestro")?.runners == [.maestro])
        let document = try self.open(project: "TestBed/maestro", runner: nil)
        #expect(Self.lines(document: document) == [
            "Flows in maestro", "journey.yaml", "like.yaml", "scroll.yaml", "subflows (1)", "start.yaml"
        ])
    }

    @Test func theIOSFolderAlone() throws {
        #expect(self.startOpening(project: "TestBed/ios")?.runners == [.xcuitest])
        let document = try self.open(project: "TestBed/ios", runner: nil)
        #expect(document.uiTests.projects.map(\.url.lastPathComponent) == ["Gestures.xcworkspace"])
    }

    @Test func anXcodeProjectOpenedDirectly() throws {
        let document = try self.open(project: "TestBed/ios/Gestures.xcodeproj", runner: nil)
        #expect(document.uiTests.projects.map(\.url.lastPathComponent) == ["Gestures.xcodeproj"])
    }

    @Test func theAndroidFolderAlone() async throws {
        #expect(self.startOpening(project: "TestBed/android")?.runners == [.instrumented])
        let document = try self.open(project: "TestBed/android", runner: nil)
        try await self.listAndroidTests(document: document)
        #expect(Self.lines(document: document) == [
            "Android Tests in android", "ComposeJourneyTest/journey", "EspressoTest/gestures", "JourneyTest/journey"
        ])
    }

    /// maestro-variety's flows are two folders down, deeper than Adept looks.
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

    // MARK: - An Adept file
    @Test func openingAnAdeptFileOpensItsProjectAndTest() throws {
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
        sheet.choose(settingsFile: FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).adept.json"))

        if let runner {
            sheet.runner = runner
        }

        sheet.save()
        return document
    }

    /// Every test opens its test bed for the first time: the app forgets the projects other tests opened.
    private static func forgetProjects() {
        try? FileManager.default.removeItem(at: AdeptState.url)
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

    /// What the left panel shows, as the UI tests read it, with every folder of flows open.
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

        for project in document.androidTests.projects {
            lines.append("Android Tests in \(project.name)")

            if (project.modules?.count ?? 0) > 1, let module = project.modulePath {
                lines.append("Menu: \(module)")
            }

            if case .ready(let variants) = project.moduleVariants, variants.count > 1, let variant = project.variant {
                lines.append("Menu: \(variant)")
            }

            lines += AndroidTestChoice.choices(tests: project.tests).map(\.title)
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
