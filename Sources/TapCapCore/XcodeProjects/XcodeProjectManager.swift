//
//  XcodeProjectManager.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import PathKit
import XcodeProj

public enum XcodeProjectError: Error, CustomStringConvertible {
    case buildFailed(String)
    case listFailed(String)

    /// The last listing's failure, as it was described then: nothing has changed since.
    case stillFailing(String)

    public var description: String {
        switch self {
        case .buildFailed(let output):
            return "The UI tests didn't build. The end of xcodebuild's output:\n\(output)"

        case .listFailed(let output):
            return "Couldn't list the UI tests: \(output)"

        case .stillFailing(let failure):
            return failure
        }
    }
}

/// Everything TapCap knows about Xcode projects: which ones are in a folder, their schemes, and the
/// tests each scheme runs. It keeps no state, so it isn't a singleton. Running a test is
/// `XCUITestRunner`'s job.
///
/// Xcode has no list of a scheme's tests to read: a scheme (or its test plan) names test
/// *targets*, and only building them says which tests they hold. So a test list has two goals that
/// pull against each other:
///
/// - **Accuracy:** a change to the tests is never missed. `UITestInputs` finds the files that
///   decide a scheme's tests and fingerprints their contents; a different fingerprint means the
///   list is out of date.
/// - **Performance:** nothing is built unless it has to be. `TestListStore` keeps each list with
///   its fingerprint, and while the fingerprint matches, the saved list is the answer.
///
/// README.md, beside this file, explains the whole of it.
public struct XcodeProjectManager: Sendable {

    public init() {
    }

    /// The Xcode projects and workspaces in a folder or the folder inside it ("ios/App.xcodeproj"),
    /// sorted by path. A workspace hides the project of the same name beside it (CocoaPods'
    /// pairs), since the workspace is what builds.
    public func projects(in folder: URL) -> [URL] {
        let root = folder.standardizedFileURL
        var found: [URL] = []

        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                        options: [.skipsHiddenFiles, .skipsPackageDescendants])

        while let url = enumerator?.nextObject() as? URL {
            if SkippedFolders.names.contains(url.lastPathComponent) {
                enumerator?.skipDescendants()
                continue
            }

            if TapCapFile.isXcodeProject(url: url) {
                found.append(url.standardizedFileURL)
                continue
            }

            // Only the folder itself and the folders directly inside it.
            if (enumerator?.level ?? 0) >= 2 {
                enumerator?.skipDescendants()
            }
        }

        let workspaces = Set(found.filter { url in
            return url.pathExtension == "xcworkspace"
        }.map { url in
            return url.deletingPathExtension().path
        })

        return found.filter { url in
            return url.pathExtension == "xcworkspace" || !workspaces.contains(url.deletingPathExtension().path)
        }.sorted { first, second in
            return first.path.localizedStandardCompare(second.path) == .orderedAscending
        }
    }

    /// Whether a project or workspace has a UI test target. Only its project files are read, so it's quick.
    /// One that can't be read counts as having one: better to offer it than to hide it.
    public func hasUITests(project: URL) -> Bool {
        do {
            let projects = project.pathExtension.lowercased() == "xcworkspace" ? try UITestInputs.projects(workspace: project) : [project]

            return try projects.contains { project in
                return try XcodeProj(path: Path(project.path)).pbxproj.nativeTargets.contains { target in
                    return target.productType == .uiTestBundle
                }
            }
        } catch {
            return true
        }
    }

    /// The schemes in a project or workspace.
    public func schemes(project: URL) async throws -> [String] {
        let flag = project.pathExtension.lowercased() == "xcworkspace" ? "-workspace" : "-project"
        let output = try await Shell.run(executable: "/usr/bin/xcrun", arguments: ["xcodebuild", "-list", "-json", flag, project.path])
        let list = try JSONDecoder().decode(SchemeList.self, from: Data(output.utf8))
        return list.project?.schemes ?? list.workspace?.schemes ?? []
    }

    /// A scheme's tests, from the saved list when the files that decide them haven't changed since
    /// it was made, otherwise by building and listing them (and saving the new list).
    ///
    /// - Parameters:
    ///   - refresh: build and list even if the saved list is current.
    ///   - keepFailure: if listing failed last time and nothing in the project's folder has changed
    ///     since, fail the same way without building. For checks nobody asked for, which would
    ///     otherwise build a broken project again and again.
    ///   - device: the simulator to build for; only asked for when a build is needed.
    ///   - watch: the files and folders to watch. Given before anything is read or built, so a
    ///     change made meanwhile is noticed; given again, wider, if listing fails.
    ///   - step: what the build is doing, as it changes.
    public func testList(project: URL, scheme: String, refresh: Bool, keepFailure: Bool = false,
                         device: () async throws -> any Device, watch: ([URL]) -> Void,
                         step: @escaping @Sendable (String) -> Void) async throws -> TestListResult {
        let inputs = UITestInputs.find(project: project, scheme: scheme)
        watch(inputs.watchedPaths)
        let xcodeVersion = await TapCapVersion.xcode()
        let saved = TestListStore.load(project: project, scheme: scheme)
        let (fingerprint, hashes) = inputs.fingerprint(xcodeVersion: xcodeVersion, known: saved?.hashes ?? [:])

        if !refresh, let saved, saved.failure == nil, saved.fingerprint == fingerprint {
            return TestListResult(tests: saved.tests, wasSaved: true)
        }

        // Taken before building, so a change made during the build counts as one.
        let everything = UITestInputs.everything(project: project)
        let stamp = everything.stamp(xcodeVersion: xcodeVersion)

        if !refresh && keepFailure, let failure = saved?.failure, saved?.fingerprint == stamp {
            watch(everything.watchedPaths)
            throw XcodeProjectError.stillFailing(failure)
        }

        let chosen = try await device()
        var record = TestListRecord(project: project.standardizedFileURL.path, scheme: scheme, tests: [],
                                    fingerprint: fingerprint, hashes: hashes, listed: Date(), format: TestListRecord.currentFormat)

        do {
            record.tests = try await self.tests(project: project, scheme: scheme, device: chosen, step: step)
        } catch let error where !(error is CancellationError) {
            // The fix can be anywhere in the project, not just in its tests.
            record.fingerprint = stamp
            record.failure = String(describing: error)
            TestListStore.save(record: record)
            watch(everything.watchedPaths)
            throw error
        }

        TestListStore.save(record: record)
        return TestListResult(tests: record.tests, wasSaved: false)
    }

    /// Every test a scheme runs, as -only-testing identifiers ("Target/Class/testMethod"). Listing
    /// needs the tests built for a real simulator, so this builds them first.
    ///
    /// - Parameter step: what the build is doing, as it changes ("Compiling JourneyUITests.swift").
    public func tests(project: URL, scheme: String, device: any Device,
                      step: @escaping @Sendable (String) -> Void) async throws -> [String] {
        let common = Self.arguments(project: project, scheme: scheme) + ["-destination", "id=\(device.id)"]
        let output = OutputTail()

        try await Self.buildForTesting(project: project, scheme: scheme, device: device, output: output) { line in
            // Reported only when it changes: xcodebuild prints some tasks more than once.
            if let described = BuildStep.describe(line: line), output.isNew(step: described) {
                step(described)
            }
        }

        // Written to a file: on standard output the list is mixed with xcodebuild's own messages.
        let listFile = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-tests-\(UUID().uuidString).json")

        defer {
            try? FileManager.default.removeItem(at: listFile)
        }

        try await Shell.run(executable: "/usr/bin/xcrun", arguments: [
            "xcodebuild", "test-without-building", "-enumerate-tests", "-test-enumeration-format", "json",
            "-test-enumeration-style", "hierarchical", "-test-enumeration-output-path", listFile.path
        ] + common)

        return try self.tests(enumeration: String(decoding: try Data(contentsOf: listFile), as: UTF8.self))
    }

    /// Builds a scheme's tests, to list them or to run one. Canceling the task stops the build.
    ///
    /// - Parameters:
    ///   - output: keeps the end of the build's output, for the error if it fails.
    ///   - line: each line xcodebuild prints.
    static func buildForTesting(project: URL, scheme: String, device: any Device, options: [String] = [], output: OutputTail = OutputTail(),
                                line: @escaping @Sendable (String) -> Void) async throws {
        let build = StreamingProcess(executable: "/usr/bin/xcrun", arguments: ["xcodebuild", "build-for-testing"] + options
                                     + self.arguments(project: project, scheme: scheme) + ["-destination", "id=\(device.id)"])

        try build.start { text in
            output.add(line: text)
            line(text)
        }

        let status = await withTaskCancellationHandler {
            return await build.wait()
        } onCancel: {
            build.interrupt()
        }

        try Task.checkCancellation()

        if status != 0 {
            throw XcodeProjectError.buildFailed(output.text())
        }
    }

    /// The tests in `-enumerate-tests` JSON (hierarchical).
    func tests(enumeration output: String) throws -> [String] {
        let list: TestEnumeration

        do {
            list = try JSONDecoder().decode(TestEnumeration.self, from: Data(output.utf8))
        } catch {
            throw XcodeProjectError.listFailed("xcodebuild's list of tests couldn't be read.")
        }

        if let error = list.errors.first {
            throw XcodeProjectError.listFailed(error)
        }

        var tests: [String] = []

        // Plan → target → class → test. Method names come with parentheses: "testJourney()".
        func collect(node: TestNode, path: [String]) {
            // What the scheme skips (its SkippedTests) is listed too, marked disabled: the scheme won't run it.
            if node.disabled == true {
                return
            }

            if node.kind == "test" {
                let name = node.name.hasSuffix("()") ? String(node.name.dropLast(2)) : node.name
                tests.append((path + [name]).joined(separator: "/"))
                return
            }

            let next = node.kind == "plan" ? path : path + [node.name]

            for child in node.children ?? [] {
                collect(node: child, path: next)
            }
        }

        for node in list.values {
            collect(node: node, path: [])
        }

        return tests
    }

    /// The arguments that name a project or workspace and a scheme to xcodebuild.
    static func arguments(project: URL, scheme: String) -> [String] {
        let flag = project.pathExtension.lowercased() == "xcworkspace" ? "-workspace" : "-project"
        return [flag, project.path, "-scheme", scheme]
    }

    private struct SchemeList: Decodable {
        let project: Schemes?
        let workspace: Schemes?
    }

    private struct Schemes: Decodable {
        let schemes: [String]
    }

    private struct TestEnumeration: Decodable {
        let errors: [String]
        let values: [TestNode]
    }

    private struct TestNode: Decodable {
        let kind: String
        let name: String
        let disabled: Bool?
        let children: [TestNode]?
    }
}

/// A scheme's tests.
public struct TestListResult: Sendable {
    public var tests: [String]

    /// Whether the list is the saved one (nothing that decides it has changed), not a new build.
    public var wasSaved: Bool
}
