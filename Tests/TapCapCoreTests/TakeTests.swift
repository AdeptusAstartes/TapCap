//
//  TakeTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import TapCapCore

struct TakeTests {

    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func takeRecordRoundTrips() throws {
        let takesFolder = try self.makeFolder()
        let folder = takesFolder.appendingPathComponent("2026-12-15 13.07.27")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let touch = Touch(kind: .tap, start: 1.5, from: VideoPoint(x: 10, y: 20), to: VideoPoint(x: 10, y: 20), move: 0)
        let record = TakeRecord(tapCapFile: "/a.tapcap.json", flow: "/a.yaml",
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 3,
                                recordingStart: Date(timeIntervalSince1970: 1_000_000.125), driverLog: nil, touches: [touch], passed: true,
                                runnerVersion: "2.14.0", deviceToolVersion: "27.2", tapCapVersion: "0.1.0", settings: TapCapSettings())
        let take = Take(folder: folder, record: record)
        try take.save()

        let loaded = try Take.load(folder: folder)
        #expect(loaded.record == record)

        let listed = Take.list(in: takesFolder).map { take in
            return take.record
        }
        #expect(listed == [record])
    }

    // A take is selected by its path once it's recorded, so the list has to give the path it was
    // recorded with, not the one a symlink leads to.
    @Test func takesBehindASymlinkKeepTheirPath() throws {
        let folder = try self.makeFolder()
        let real = folder.appendingPathComponent("real")
        let link = folder.appendingPathComponent("link")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let take = try Take.makeFolder(in: link, date: Date())
        try Data().write(to: take.appendingPathComponent("recording.mov"))

        let listed = Take.scan(folder: link).unreadable.map { take in
            return take.folder.path
        }
        #expect(listed == [take.path])
    }

    // A UI test can't run on Android, and the take says so before it records anything.
    @Test func uiTestIsRefusedOnAnEmulator() async throws {
        let folder = try self.makeFolder()
        let project = folder.appendingPathComponent("App.xcodeproj")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        let file = TapCapFile.makeProject(workspace: project, runner: .maestro, url: folder.appendingPathComponent("App.tapcap.json"), takesFolder: folder)
            .picking(test: "UITests/LoginTests/testLogin", scheme: "App", project: project)
        let session = TakeSession(file: file, device: EmulatorDevice(serial: "emulator-5554", name: "Pixel", deviceType: "pixel"))

        let error = await #expect(throws: TakeSessionError.self) {
            try await session.run(renderer: nil) { event in
            }
        }
        #expect(error?.description == "Pixel is an Android emulator, and this automation only runs on an iOS simulator.")
    }

    // Takes from before Android don't say which platform they were recorded on.
    @Test func takeFromBeforePlatformsStillLoads() throws {
        let folder = try self.makeFolder()
        let json = """
            {"format": 2, "tapCapFile": "/a.tapcap.json", "flow": "/a.yaml", "scale": 3, "touches": [], "recordingStart": "2026-12-16T15:35:26.125Z",
             "device": {"udid": "UDID", "name": "iPhone", "deviceType": "type"}, "maestroVersion": "2.14.0", "xcodeVersion": "27.2", "tapCapVersion": "0.1.0"}
            """
        try Data(json.utf8).write(to: folder.appendingPathComponent(Take.recordFileName))

        let take = try Take.load(folder: folder)
        #expect(take.record.device.name == "iPhone")
        #expect(take.record.device.platform == nil)

        // Its versions were saved under names that only fit Maestro on a simulator.
        #expect(take.record.runnerVersion == "2.14.0")
        #expect(take.record.deviceToolVersion == "27.2")
    }

    // A take recorded before a setting existed must still load, with the default filled in.
    @Test func takeFromBeforeANewSettingStillLoads() throws {
        let folder = try self.makeFolder()
        let record = TakeRecord(tapCapFile: "/a.tapcap.json", flow: "/a.yaml",
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 3,
                                recordingStart: Date(timeIntervalSince1970: 1_000_000), driverLog: nil, touches: [], passed: true,
                                runnerVersion: "2.14.0", deviceToolVersion: "27.2", tapCapVersion: "0.1.0", settings: TapCapSettings(),
                                exportedSettings: TapCapSettings())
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
        let record = TakeRecord(tapCapFile: "/a.tapcap.json", flow: "/a.yaml",
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 3,
                                recordingStart: Date(timeIntervalSince1970: 1_000_000), driverLog: nil, touches: [], passed: true,
                                runnerVersion: "2.14.0", deviceToolVersion: "27.2", tapCapVersion: "0.1.0", settings: TapCapSettings())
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

    // A take and its copies are told apart by when they were put in the folder, whatever the folders are called.
    @Test func copiesAreNumberedUnderTheirOriginal() throws {
        let takesFolder = try self.makeFolder()
        let original = takesFolder.appendingPathComponent("renamed original")
        let copy = takesFolder.appendingPathComponent("a better name")
        let secondCopy = takesFolder.appendingPathComponent("2026-12-16 09.00.00 copy")
        let newer = takesFolder.appendingPathComponent("newer")
        var record = TakeRecord(tapCapFile: "/a.tapcap.json", flow: "/a.yaml",
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 3,
                                recordingStart: Date(timeIntervalSince1970: 1_000_000.389), driverLog: nil, touches: [], passed: true,
                                runnerVersion: "2.14.0", deviceToolVersion: "27.2", tapCapVersion: "0.1.0", settings: TapCapSettings())

        try FileManager.default.createDirectory(at: original, withIntermediateDirectories: true)
        try Take(folder: original, record: record).save()
        try FileManager.default.copyItem(at: original, to: copy)
        try FileManager.default.copyItem(at: copy, to: secondCopy)

        record.recordingStart = Date(timeIntervalSince1970: 1_000_001.389)
        try FileManager.default.createDirectory(at: newer, withIntermediateDirectories: true)
        try Take(folder: newer, record: record).save()

        let takes = Take.scan(folder: takesFolder).takes
        #expect(takes.map(\.name) == ["newer", "renamed original", "a better name", "2026-12-16 09.00.00 copy"])
        #expect(takes.map(\.copyNumber) == [nil, nil, 1, 2])
    }

    // The App Store's length limit is checked when a take is read, so what's said is about the videos it has now,
    // whatever was saved with it.
    @Test func warningsAboutVideosAreWorkedOut() throws {
        let folder = try self.makeFolder()
        var settings = TapCapSettings()
        settings.outputs = [.appStorePreview]
        var record = TakeRecord(tapCapFile: "/a.tapcap.json", flow: "/a.yaml",
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 3,
                                recordingStart: Date(timeIntervalSince1970: 1_000_000), driverLog: nil, touches: [], passed: true,
                                runnerVersion: "2.14.0", deviceToolVersion: "27.2", tapCapVersion: "0.1.0", settings: settings)
        record.duration = 153.4
        record.exportedSettings = settings
        record.warnings = ["No touches were found.", "The App Store preview is 153.4 seconds long. An older wording."]
        try Take(folder: folder, record: record).save()

        let original = Take.videoFolder(take: folder, output: nil)
        try FileManager.default.createDirectory(at: original, withIntermediateDirectories: true)

        for video in TakeVideo.allCases {
            try Data("video".utf8).write(to: original.appendingPathComponent(video.fileName))
        }

        var take = try Take.load(folder: folder)
        let tooLong = try #require(VideoOutput.appStorePreview.lengthWarning(duration: 153.4))
        #expect(take.warnings == ["No touches were found.", tooLong])

        take.record.exportedSettings?.outputs = []
        #expect(take.warnings == ["No touches were found."])

        #expect(VideoOutput.appStorePreview.lengthWarning(duration: 20) == nil)
        #expect(VideoOutput.square.lengthWarning(duration: 153.4) == nil)
    }

    // Format 1 takes' rendered videos are renamed to the current names when they're read.
    @Test func formatOneVideosAreRenamed() throws {
        let folder = try self.makeFolder()
        var record = TakeRecord(tapCapFile: "/a.tapcap.json", flow: "/a.yaml",
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 3,
                                recordingStart: Date(timeIntervalSince1970: 1_000_000), driverLog: nil, touches: [], passed: true,
                                runnerVersion: "2.14.0", deviceToolVersion: "27.2", tapCapVersion: "0.1.0", settings: TapCapSettings())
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

    // Up to format 3, the videos were beside .take.json; now they're in Original.
    @Test func formatThreeVideosMoveIntoOriginal() throws {
        let folder = try self.makeFolder()
        var record = TakeRecord(tapCapFile: "/a.tapcap.json", flow: "/a.yaml",
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 3,
                                recordingStart: Date(timeIntervalSince1970: 1_000_000), driverLog: nil, touches: [], passed: true,
                                runnerVersion: "2.14.0", deviceToolVersion: "27.2", tapCapVersion: "1.0.0", settings: TapCapSettings())
        record.format = 3
        try Take(folder: folder, record: record).save()

        for video in TakeVideo.allCases {
            try Data(video.fileName.utf8).write(to: folder.appendingPathComponent(video.fileName))
        }

        let take = try Take.load(folder: folder)

        for video in TakeVideo.allCases {
            #expect(try Data(contentsOf: take.url(of: video)) == Data(video.fileName.utf8))
            #expect(take.url(of: video).deletingLastPathComponent().lastPathComponent == Take.originalFolderName)
            #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent(video.fileName).path))
        }

        #expect(try Take.load(folder: folder).record.format == Take.formatVersion)
    }
}
