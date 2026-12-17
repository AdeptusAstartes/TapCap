//
//  AndroidTestModule.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation

/// A part of an Android project that has instrumented tests.
public struct AndroidTestModule: Equatable, Sendable {

    /// What Gradle calls it: ":app", ":feature:login".
    public var path: String
    public var folder: URL

    /// The builds its tests can run against: "debug", or "freeDebug" and "paidDebug".
    public var variants: [String]
    public var tests: [AndroidTest]

    /// Whether it's an app, rather than a library (whose tests don't need an app installed).
    var isApp: Bool

    /// Where its tests are: `src/androidTest`, and folders for single variants (`src/androidTestFree`).
    public var testFolders: [URL] {
        let sources = self.folder.appendingPathComponent("src")
        let folders = (try? FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)) ?? []

        return folders.filter { folder in
            return folder.lastPathComponent.hasPrefix("androidTest")
        }
    }

    /// The Gradle tasks that build and install what a variant's tests need.
    func installTasks(variant: String) -> [String] {
        let name = variant.prefix(1).uppercased() + variant.dropFirst()
        let tests = "\(self.path):install\(name)AndroidTest"
        return self.isApp ? ["\(self.path):install\(name)", tests] : [tests]
    }
}

/// One instrumented test.
public struct AndroidTest: Equatable, Identifiable, Sendable {

    /// What Android calls it: "com.example.app.JourneyTest#journey".
    public var id: String

    /// Whether it's in a file that uses Compose's own test tools. Those tests run on a simulated clock,
    /// too fast to watch, and nothing outside the app sees their touches, so they're not worth recording.
    public var usesComposeTools: Bool
}
