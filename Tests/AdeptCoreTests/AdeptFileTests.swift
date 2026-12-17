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

    @Test func findsProjectsNearTheTopOfAFolder() throws {
        let folder = try self.makeFolder()

        for path in ["App.xcodeproj", "App.xcworkspace", "ios/Gestures.xcodeproj", "Pods/Pods.xcodeproj", "a/b/Deep.xcodeproj"] {
            try FileManager.default.createDirectory(at: folder.appendingPathComponent(path), withIntermediateDirectories: true)
        }

        let names = XCUITestRunner.projects(in: folder).map { url in
            return String(url.path.dropFirst(folder.standardizedFileURL.path.count + 1))
        }

        // The workspace hides its project; Pods and folders two deep are skipped.
        #expect(names == ["App.xcworkspace", "ios/Gestures.xcodeproj"])
    }

    @Test func fingerprintChangesOnlyWithContent() throws {
        let folder = try self.makeFolder()
        let file = folder.appendingPathComponent("PreviewTests.swift")
        try Data("func testPreview() {}".utf8).write(to: file)

        // A project Adept can't read: everything in its folder counts.
        let inputs = UITestInputs.find(project: folder.appendingPathComponent("Missing.xcodeproj"), scheme: "App")
        #expect(!inputs.isPrecise)

        let first = inputs.fingerprint(xcodeVersion: "27.2")

        // Saved again unchanged: same fingerprint. A new Xcode or new contents: different.
        try Data("func testPreview() {}".utf8).write(to: file)
        #expect(inputs.fingerprint(xcodeVersion: "27.2", known: first.hashes).fingerprint == first.fingerprint)
        #expect(inputs.fingerprint(xcodeVersion: "27.3", known: first.hashes).fingerprint != first.fingerprint)

        try Data("func testPreview() {}\nfunc testMore() {}".utf8).write(to: file)
        #expect(inputs.fingerprint(xcodeVersion: "27.2", known: first.hashes).fingerprint != first.fingerprint)
    }

    @Test func listsTestsFromXcodebuildsEnumeration() throws {
        // Real `-enumerate-tests -test-enumeration-style hierarchical` output (Xcode 27.2), as
        // written to its output file.
        let output = """
        {
          "errors" : [

          ],
          "values" : [
            {
              "children" : [
                {
                  "children" : [
                    {
                      "children" : [
                        {
                          "kind" : "test",
                          "name" : "testJourney()"
                        }
                      ],
                      "kind" : "class",
                      "name" : "JourneyUITests"
                    }
                  ],
                  "kind" : "target",
                  "name" : "GesturesUITests"
                }
              ],
              "kind" : "plan",
              "name" : "Gestures"
            }
          ]
        }
        """

        #expect(try XCUITestRunner.tests(enumeration: output) == ["GesturesUITests/JourneyUITests/testJourney"])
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

    @Test func takeRecordRoundTrips() throws {
        let takesFolder = try self.makeFolder()
        let folder = takesFolder.appendingPathComponent("2026-12-15 13.07.27")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let touch = Touch(kind: .tap, start: 1.5, from: VideoPoint(x: 10, y: 20), to: VideoPoint(x: 10, y: 20), move: 0)
        let record = TakeRecord(adeptFile: "/a.adept.json", flow: "/a.yaml",
                                device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type"), scale: 3,
                                recordingStart: Date(timeIntervalSince1970: 1_000_000.125), driverLog: nil, touches: [touch], passed: true,
                                maestroVersion: "2.14.0", xcodeVersion: "27.2", adeptVersion: "0.1.0", settings: AdeptSettings())
        let take = Take(folder: folder, record: record)
        try take.save()

        let loaded = try Take.load(folder: folder)
        #expect(loaded.record == record)

        let listed = Take.list(in: takesFolder).map { take in
            return take.record
        }
        #expect(listed == [record])
    }

    // A take recorded before a setting existed must still load, with the default filled in.
    @Test func takeFromBeforeANewSettingStillLoads() throws {
        let folder = try self.makeFolder()
        let record = TakeRecord(adeptFile: "/a.adept.json", flow: "/a.yaml",
                                device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type"), scale: 3,
                                recordingStart: Date(timeIntervalSince1970: 1_000_000), driverLog: nil, touches: [], passed: true,
                                maestroVersion: "2.14.0", xcodeVersion: "27.2", adeptVersion: "0.1.0", settings: AdeptSettings(),
                                exportedSettings: AdeptSettings())
        try Take(folder: folder, record: record).save()

        // Take a style setting out of both saved copies, as an older version would have written them.
        let url = folder.appendingPathComponent(Take.recordFileName)
        var object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])

        for key in ["settings", "exportedSettings"] {
            var settings = try #require(object[key] as? [String: Any])
            var style = try #require(settings["style"] as? [String: Any])
            var fire = try #require(style["fire"] as? [String: Any])
            fire["mode"] = nil
            style["fire"] = fire
            settings["style"] = style
            object[key] = settings
        }

        try JSONSerialization.data(withJSONObject: object).write(to: url)

        let loaded = try Take.load(folder: folder)
        #expect(loaded.record == record)
    }

    // A take whose saved style can't be read at all still loads, without it.
    @Test func unreadableSettingsCopyIsDropped() throws {
        let folder = try self.makeFolder()
        let record = TakeRecord(adeptFile: "/a.adept.json", flow: "/a.yaml",
                                device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type"), scale: 3,
                                recordingStart: Date(timeIntervalSince1970: 1_000_000), driverLog: nil, touches: [], passed: true,
                                maestroVersion: "2.14.0", xcodeVersion: "27.2", adeptVersion: "0.1.0", settings: AdeptSettings())
        try Take(folder: folder, record: record).save()

        let url = folder.appendingPathComponent(Take.recordFileName)
        var object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        object["settings"] = ["style": ["indicator": "somethingRemoved"]]
        try JSONSerialization.data(withJSONObject: object).write(to: url)

        let loaded = try Take.load(folder: folder)
        #expect(loaded.record.settings == nil)
        #expect(loaded.record.recordingStart == record.recordingStart)
    }

    // Folders that look like takes but can't be read are listed with a reason, not hidden.
    @Test func unreadableTakesAreListed() throws {
        let takesFolder = try self.makeFolder()
        let interrupted = takesFolder.appendingPathComponent("2026-12-16 09.00.00")
        let damaged = takesFolder.appendingPathComponent("2026-12-16 10.00.00")
        let unrelated = takesFolder.appendingPathComponent("notes")

        for folder in [interrupted, damaged, unrelated] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }

        try Data().write(to: interrupted.appendingPathComponent("recording.mov"))
        try Data("not json".utf8).write(to: damaged.appendingPathComponent(Take.recordFileName))

        let (takes, unreadable) = Take.scan(folder: takesFolder)
        #expect(takes.isEmpty)
        #expect(unreadable.map { take in
            return take.name
        } == ["2026-12-16 10.00.00", "2026-12-16 09.00.00"])
        #expect(unreadable[1].reason.contains("interrupted"))
    }

    // Format 1 takes' rendered videos are renamed to the current names when they're read.
    @Test func formatOneVideosAreRenamed() throws {
        let folder = try self.makeFolder()
        var record = TakeRecord(adeptFile: "/a.adept.json", flow: "/a.yaml",
                                device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type"), scale: 3,
                                recordingStart: Date(timeIntervalSince1970: 1_000_000), driverLog: nil, touches: [], passed: true,
                                maestroVersion: "2.14.0", xcodeVersion: "27.2", adeptVersion: "0.1.0", settings: AdeptSettings())
        record.format = 1
        try Take(folder: folder, record: record).save()
        try Data("overlay".utf8).write(to: folder.appendingPathComponent("touches.mov"))
        try Data("combined".utf8).write(to: folder.appendingPathComponent("preview.mp4"))

        let take = try Take.load(folder: folder)
        #expect(try Data(contentsOf: take.touchOverlayURL) == Data("overlay".utf8))
        #expect(try Data(contentsOf: take.combinedURL) == Data("combined".utf8))
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("touches.mov").path))
        #expect(try Take.load(folder: folder).record.format == Take.formatVersion)
    }
}
