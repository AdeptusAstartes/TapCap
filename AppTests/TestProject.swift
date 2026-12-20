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
}
