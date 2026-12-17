//
//  AndroidTestModule.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation

/// A part of an Android project that has instrumented tests: what's in its files, without asking Gradle.
public struct AndroidTestModule: Equatable, Sendable {
    static let testFolder = "androidTest"

    /// What Gradle calls it: ":app", ":feature:login". It's where the module is in the project.
    public var path: String
    public var folder: URL

    /// The tests of every variant. `tests(variant:)` has the ones that can be run together.
    public var tests: [AndroidTest] = []

    /// The builds its tests can run against. Only `testModules(project:)` fills this in.
    public var variants: [String] = []

    /// Where its tests are: `src/androidTest`, and folders for single variants (`src/androidTestFree`).
    public var testFolders: [URL] {
        return Self.testFolders(module: self.folder)
    }

    /// The tests in one variant's test app: every variant's, and the ones only it has.
    public func tests(variant: String) -> [AndroidTest] {
        let name = Self.taskName(variant: variant)

        return self.tests.filter { test in
            return test.onlyIn.isEmpty || name.contains(test.onlyIn)
        }
    }

    static func testFolders(module: URL) -> [URL] {
        let sources = module.appendingPathComponent("src")
        let folders = (try? FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)) ?? []

        return folders.filter { folder in
            return folder.lastPathComponent.hasPrefix(Self.testFolder)
        }.sorted { first, second in
            return first.path.localizedStandardCompare(second.path) == .orderedAscending
        }
    }

    /// The part of variants' names that a folder's tests are only for: "Free" for `androidTestFree`,
    /// "" for `androidTest`.
    static func onlyIn(testFolder folder: URL) -> String {
        return String(folder.lastPathComponent.dropFirst(Self.testFolder.count))
    }

    /// A variant as Gradle writes it inside a task's name: "FreeDebug".
    static func taskName(variant: String) -> String {
        return variant.prefix(1).uppercased() + variant.dropFirst()
    }
}

/// One instrumented test, or a class whose tests can't be told from the project's files (a suite, or one
/// that inherits them from a library).
public struct AndroidTest: Equatable, Identifiable, Sendable {

    /// What Android calls it: "com.example.app.JourneyTest#journey", or the class alone.
    public var id: String

    /// The part of variants' names this test is only for, like "Free". Empty for every variant.
    var onlyIn = ""

    /// Always false now, until nothing uses it.
    public var usesComposeTools: Bool {
        return false
    }
}
