//
//  TestProject.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation

/// A small project made on disk for one test, in the test home folder (see `AppHomeTests`).
struct TestProject {
    let url: URL

    /// Unique, because a new project's settings file is named after it, in one folder for all projects.
    let name = "Project \(UUID().uuidString.prefix(8))"

    /// A folder for this test alone, with the project in it: for the test's other folders, like its takes.
    let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Projects/\(UUID().uuidString)")

    init() throws {
        self.url = self.folder.appendingPathComponent(self.name)
        try FileManager.default.createDirectory(at: self.url, withIntermediateDirectories: true)
    }

    /// Adds a Maestro flow.
    @discardableResult
    func addFlow(path: String) throws -> URL {
        return try self.write(path: path, text: "appId: com.example.app\n---\n- launchApp\n")
    }

    /// Adds an Android project: a Gradle wrapper and a module with a UI test. Nothing runs it.
    func addAndroidProject() throws {
        try self.write(path: "gradlew", text: "#!/bin/sh\nexit 1\n")
        try self.write(path: "app/src/androidTest/java/com/example/app/JourneyTest.kt", text: """
            package com.example.app

            import org.junit.Test

            class JourneyTest {
                @Test fun journey() {
                }
            }
            """)
    }

    @discardableResult
    func write(path: String, text: String) throws -> URL {
        let file = self.url.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    /// Makes a take of a flow, as `tapcap take` leaves it, without its videos. It's named after when it was recorded.
    @discardableResult
    func makeTake(file: TapCapFile, flow: URL, name: String = "2026-12-17 10.00.00") throws -> URL {
        let folder = file.picking(flow: flow).takesFolderURL.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let recordingStart = name.replacing(" ", with: "T").replacing(".", with: ":") + ".000Z"
        let record = """
            {
              "tapCapFile": "\(file.url.path)",
              "tapCapVersion": "development build",
              "device": { "deviceType": "iPhone", "name": "iPhone", "platform": "iOS", "udid": "test" },
              "deviceToolVersion": "27.2",
              "flow": "\(flow.path)",
              "format": 4,
              "passed": true,
              "recordingStart": "\(recordingStart)",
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
