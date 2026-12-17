//
//  AdeptFileTests.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation
import Testing
@testable import AdeptCore

struct AdeptFileTests {

    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("adept-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func write(json: String, in folder: URL, name: String = "demo.adept.json") throws -> URL {
        let url = folder.appendingPathComponent(name)
        try Data(json.utf8).write(to: url)
        return url
    }

    @Test func newFileIsExhaustiveAndRoundTrips() throws {
        let folder = try self.makeFolder()
        let flow = folder.appendingPathComponent("preview.yaml")
        let file = AdeptFile.makeNew(flow: flow)
        try file.save()

        #expect(file.url.lastPathComponent == "preview.adept.json")
        #expect(file.settings.flow == "preview.yaml")
        #expect(file.settings.takesFolder == "~/Movies/Adept/preview")

        let text = String(decoding: try Data(contentsOf: file.url), as: UTF8.self)
        #expect(text.contains("\"holeSpeed\""))
        #expect(text.contains("\"glitch\""))
        #expect(text.contains("\"springBounce\""))

        let loaded = try AdeptFile.load(url: file.url)
        #expect(loaded.settings == file.settings)
        #expect(loaded.unknownSettings.isEmpty)
    }

    @Test func olderFilesRunMaestro() throws {
        let folder = try self.makeFolder()
        let url = try self.write(json: #"{"adept": 4, "flow": "a.yaml"}"#, in: folder)
        let file = try AdeptFile.load(url: url)

        #expect(file.settings.runner == .maestro)
        #expect(file.runner is MaestroRunner)
    }

    @Test func uiTestFileNamesItsProjectSchemeAndTest() throws {
        let folder = try self.makeFolder()
        let project = folder.appendingPathComponent("ios/App.xcodeproj")
        let file = AdeptFile.makeNew(project: project, scheme: "App", test: "AppUITests/PreviewTests/testPreview")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        try file.save()

        #expect(file.url.lastPathComponent == "testPreview.adept.json")
        #expect(file.url.deletingLastPathComponent().lastPathComponent == "ios")
        #expect(file.targetName == "testPreview")

        let loaded = try AdeptFile.load(url: file.url)
        #expect(loaded.settings.runner == .xcuitest)
        #expect(loaded.projectURL.path == project.standardizedFileURL.path)
        #expect(loaded.runner is XCUITestRunner)
        try loaded.runner.checkTarget()

        // A UI test file must name its scheme.
        let missing = try self.write(json: #"{"adept": 5, "runner": "xcuitest", "project": "ios/App.xcodeproj", "test": "AppUITests"}"#, in: folder, name: "bad.adept.json")

        #expect(throws: AdeptFileError.self) {
            try AdeptFile.load(url: missing)
        }
    }

    // Classes often have tests with the same name, and each needs an Adept file of its own.
    @Test func uiTestsWithTheSameNameGetFilesOfTheirOwn() throws {
        let folder = try self.makeFolder()
        let project = folder.appendingPathComponent("App.xcodeproj")
        let tests = ["UITests/LoginTests/testLaunch", "UITests/CartTests/testLaunch", "SlowUITests/CartTests/testLaunch"]
        var names: [String] = []

        for test in tests {
            let file = AdeptFile.makeNew(project: project, scheme: "App", test: test)
            try file.save()
            names.append(file.name)
        }

        // The same test in another project.
        let other = AdeptFile.makeNew(project: folder.appendingPathComponent("Other.xcodeproj"), scheme: "Other", test: tests[2])
        try other.save()
        names.append(other.name)
        #expect(names == ["testLaunch", "CartTests-testLaunch", "SlowUITests-CartTests-testLaunch", "Other-SlowUITests-CartTests-testLaunch"])

        // Each is found again, whatever was made since.
        for (test, name) in zip(tests, names) {
            #expect(AdeptFile.makeNew(project: project, scheme: "App", test: test).name == name)
        }
    }

    @Test func androidTestFileNamesItsProjectModuleVariantAndTest() throws {
        let project = try self.makeFolder()
        let file = AdeptFile.makeNew(gradleProject: project, module: ":app", variant: "debug", test: "com.example.app.JourneyTest#journey")
        try file.save()

        #expect(file.name == "journey")
        #expect(file.targetName == "journey")
        #expect(try AdeptFile.load(url: file.url).projectURL.path == project.standardizedFileURL.path)

        // Others with the same name get longer ones; a whole class is named after the class.
        let tests = [("com.example.app.CartTest#journey", "CartTest-journey"), ("com.example.app.CartTest", "CartTest")]

        for (test, name) in tests {
            let other = AdeptFile.makeNew(gradleProject: project, module: ":app", variant: "debug", test: test)
            try other.save()
            #expect(other.name == name)
        }

        #expect(AdeptFile.makeNew(gradleProject: project, module: ":app", variant: "debug", test: "com.example.app.JourneyTest#journey").name == "journey")

        // It has to say which module and variant.
        let missing = try self.write(json: #"{"adept": 5, "runner": "instrumented", "project": ".", "test": "com.example.app.JourneyTest"}"#, in: project, name: "bad.adept.json")

        #expect(throws: AdeptFileError.self) {
            try AdeptFile.load(url: missing)
        }
    }

    // Choosing another scheme or variant for a test that has a file uses it, and keeps the rest.
    @Test func existingFileGetsTheSchemeAskedFor() throws {
        let project = try self.makeFolder().appendingPathComponent("App.xcodeproj")
        let test = "UITests/LoginTests/testLogin"
        var file = AdeptFile.makeNew(project: project, scheme: "App", test: test)
        #expect(try file.existing() == nil)
        file.settings.style.touchSize = 77
        try file.save()

        #expect(try AdeptFile.makeNew(project: project, scheme: "Staging", test: test).existing()?.settings.scheme == "Staging")
        let saved = try AdeptFile.load(url: file.url)
        #expect(saved.settings.scheme == "Staging")
        #expect(saved.settings.style.touchSize == 77)
    }

    // A flow's Adept file can have the test's name too.
    @Test func uiTestDoesNotTakeAFlowsFile() throws {
        let folder = try self.makeFolder()
        try AdeptFile.makeNew(flow: folder.appendingPathComponent("testLaunch.yaml")).save()
        let url = AdeptFile.url(forTest: "UITests/LoginTests/testLaunch", project: folder.appendingPathComponent("App.xcodeproj"))
        #expect(url.lastPathComponent == "LoginTests-testLaunch.adept.json")
    }

    // A damaged file is opened, so the person hears what's wrong with it, not passed over.
    @Test func damagedUITestFileIsNotPassedOver() throws {
        let folder = try self.makeFolder()
        let damaged = try self.write(json: "{", in: folder, name: "testLaunch.adept.json")
        #expect(AdeptFile.url(forTest: "UITests/LoginTests/testLaunch", project: folder.appendingPathComponent("App.xcodeproj")).path == damaged.path)
    }

    @Test func missingSettingsGetDefaults() throws {
        let folder = try self.makeFolder()
        let url = try self.write(json: #"{"adept": 1, "flow": "flows/a.yaml", "style": {"touchSize": 200, "timing": {"hold": 1}}}"#, in: folder)
        let file = try AdeptFile.load(url: url)

        #expect(file.settings.style.touchSize == 200)
        #expect(file.settings.style.timing.hold == 1)
        #expect(file.settings.style.timing.fadeOut == Timing().fadeOut)
        #expect(file.settings.takesFolder == "~/Movies/Adept/demo")
        #expect(file.flowURL.path == folder.appendingPathComponent("flows/a.yaml").standardizedFileURL.path)
    }

    @Test func badValueNamesTheSettingAndFile() throws {
        let folder = try self.makeFolder()
        let url = try self.write(json: #"{"adept": 1, "flow": "a.yaml", "style": {"timing": {"hold": "long"}}}"#, in: folder)

        do {
            _ = try AdeptFile.load(url: url)
            Issue.record("Expected an error")
        } catch {
            let message = String(describing: error)
            #expect(message.contains("style.timing.hold"))
            #expect(message.contains(url.path))
        }
    }

    @Test func unknownIndicatorIsAnError() throws {
        let folder = try self.makeFolder()
        let url = try self.write(json: #"{"adept": 1, "flow": "a.yaml", "style": {"indicator": "circle"}}"#, in: folder)

        #expect(throws: AdeptFileError.self) {
            try AdeptFile.load(url: url)
        }
    }

    @Test func badColorIsAnError() throws {
        let folder = try self.makeFolder()
        let url = try self.write(json: #"{"adept": 1, "flow": "a.yaml", "style": {"color": "orange"}}"#, in: folder)

        #expect(throws: AdeptFileError.self) {
            try AdeptFile.load(url: url)
        }
    }

    @Test func unknownSettingsAreReported() throws {
        let folder = try self.makeFolder()
        let url = try self.write(json: ##"{"adept": 1, "flow": "a.yaml", "style": {"colr": "#FF0000"}}"##, in: folder)
        let file = try AdeptFile.load(url: url)

        #expect(file.unknownSettings == ["style.colr"])
    }

    @Test func formatOneSizeBecomesTouchSize() throws {
        let folder = try self.makeFolder()
        let url = try self.write(json: #"{"adept": 1, "flow": "a.yaml", "style": {"size": 150}}"#, in: folder)
        let file = try AdeptFile.load(url: url)

        #expect(file.settings.style.touchSize == 150)
        #expect(file.settings.adept == AdeptFile.formatVersion)
        #expect(file.unknownSettings.isEmpty)
    }

    @Test func formatTwoRippleBecomesPulse() throws {
        let folder = try self.makeFolder()
        let url = try self.write(json: #"{"adept": 2, "flow": "a.yaml", "style": {"ripple": {"enabled": false, "growth": 3}}}"#, in: folder)
        let file = try AdeptFile.load(url: url)

        #expect(file.settings.style.pulse.enabled == false)
        #expect(file.settings.style.pulse.growth == 3)
        #expect(file.unknownSettings.isEmpty)
    }

    @Test func formatThreeEffectsAndStyleSettingsMoveToTheirGroups() throws {
        let folder = try self.makeFolder()
        let json = #"{"adept": 3, "flow": "a.yaml", "style": {"indicator": "sonar", "neon": {"enabled": true, "wake": 0.3}, "settings": {"sonarRings": 7, "fireTravel": 0.9}}}"#
        let url = try self.write(json: json, in: folder)
        let file = try AdeptFile.load(url: url)

        #expect(file.settings.style.effects.neon.enabled)
        #expect(file.settings.style.effects.neon.wake == 0.3)
        #expect(file.settings.style.sonar.rings == 7)
        #expect(file.settings.style.fire.travel == 0.9)
        #expect(file.unknownSettings.isEmpty)
    }

    @Test func newerFormatIsRefused() throws {
        let folder = try self.makeFolder()
        let url = try self.write(json: #"{"adept": 99, "flow": "a.yaml"}"#, in: folder)

        #expect(throws: AdeptFileError.self) {
            try AdeptFile.load(url: url)
        }
    }
}
