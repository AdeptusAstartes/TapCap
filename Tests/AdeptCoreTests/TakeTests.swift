//
//  TakeTests.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import AdeptCore

struct TakeTests {

    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("adept-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func takeRecordRoundTrips() throws {
        let takesFolder = try self.makeFolder()
        let folder = takesFolder.appendingPathComponent("2026-12-15 13.07.27")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let touch = Touch(kind: .tap, start: 1.5, from: VideoPoint(x: 10, y: 20), to: VideoPoint(x: 10, y: 20), move: 0)
        let record = TakeRecord(adeptFile: "/a.adept.json", flow: "/a.yaml",
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 3,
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

    // Takes from before Android don't say which platform they were recorded on.
    @Test func takeFromBeforePlatformsStillLoads() throws {
        let folder = try self.makeFolder()
        let json = """
            {"format": 2, "adeptFile": "/a.adept.json", "flow": "/a.yaml", "scale": 3, "touches": [], "recordingStart": "2026-12-16T15:35:26.125Z",
             "device": {"udid": "UDID", "name": "iPhone", "deviceType": "type"}, "maestroVersion": "2.14.0", "xcodeVersion": "27.2", "adeptVersion": "0.1.0"}
            """
        try Data(json.utf8).write(to: folder.appendingPathComponent(Take.recordFileName))

        let take = try Take.load(folder: folder)
        #expect(take.record.device.name == "iPhone")
        #expect(take.record.device.platform == nil)
    }

    // A take recorded before a setting existed must still load, with the default filled in.
    @Test func takeFromBeforeANewSettingStillLoads() throws {
        let folder = try self.makeFolder()
        let record = TakeRecord(adeptFile: "/a.adept.json", flow: "/a.yaml",
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 3,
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
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 3,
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
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 3,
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
