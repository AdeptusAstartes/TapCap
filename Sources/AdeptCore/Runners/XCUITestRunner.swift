//
//  XCUITestRunner.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

public enum XCUITestError: Error, CustomStringConvertible {
    case buildFailed(String)
    case listFailed(String)

    public var description: String {
        switch self {
        case .buildFailed(let output):
            return "The UI tests didn't build. The end of xcodebuild's output:\n\(output)"

        case .listFailed(let output):
            return "Couldn't list the UI tests: \(output)"
        }
    }
}

/// Runs an XCUITest. The tests are built first (`xcodebuild build-for-testing`), before recording
/// starts, so the build isn't in the video; then `xcodebuild test-without-building` runs only the
/// chosen test, class or target. Touches come from the simulator's recap log, as for Maestro.
/// Builds use Xcode's usual DerivedData, so they're as quick as building in Xcode.
public struct XCUITestRunner: TestRunner {
    public let file: AdeptFile

    /// XCUITest is part of Xcode, so its version is Xcode's.
    public var title: String {
        return "Xcode"
    }

    public var testedVersions: [String] {
        return AdeptVersion.testedXcodeVersions
    }

    public var builds: Bool {
        return true
    }

    public init(file: AdeptFile) {
        self.file = file
    }

    public func checkTarget() throws {
        try self.file.checkProject()
    }

    public func version() async throws -> String {
        return await AdeptVersion.xcode()
    }

    /// Another XCTest runner on the device (Maestro's driver, or a test still running) would
    /// collide with this one.
    public func leftoverProblem(device: SimulatorDevice) async -> String? {
        guard (try? await Maestro.driver(udid: device.udid)) != nil else {
            return nil
        }

        return "An XCTest runner is already running on \(device.name): Maestro's driver (from Maestro Studio, the Maestro MCP or an earlier run) or another test. The UI test can't run until it's stopped."
    }

    public func stopLeftover(device: SimulatorDevice) async {
        if let driver = try? await Maestro.driver(udid: device.udid) {
            await Maestro.stop(driver: driver)
        }
    }

    public func build(device: SimulatorDevice, line: @escaping @Sendable (String) -> Void) async throws {
        let build = StreamingProcess(executable: "/usr/bin/xcrun", arguments: ["xcodebuild", "build-for-testing", "-quiet"]
                                     + Self.projectArguments(project: self.file.projectURL, scheme: self.file.settings.scheme)
                                     + ["-destination", "id=\(device.udid)"])
        let output = OutputTail()

        try build.start { text in
            output.add(line: text)
            line(text)
        }

        // Stopping the take while it builds stops the build.
        let status = await withTaskCancellationHandler {
            return await build.wait()
        } onCancel: {
            build.interrupt()
        }

        try Task.checkCancellation()

        if status != 0 {
            throw XCUITestError.buildFailed(output.text())
        }
    }

    public func makeRun(device: SimulatorDevice) throws -> any TestRun {
        return ProcessTestRun(executable: "/usr/bin/xcrun", arguments: ["xcodebuild", "test-without-building"]
                              + Self.projectArguments(project: self.file.projectURL, scheme: self.file.settings.scheme)
                              + ["-destination", "id=\(device.udid)", "-only-testing:\(self.file.settings.test)"])
    }

    public func makeTouchSource(device: SimulatorDevice) async throws -> any TouchSource {
        let display = try await Simulator.display(of: device)
        return RecapTouchSource(udid: device.udid, display: display)
    }

    /// `xcodebuild test-without-building` exits when the test is done, leaving nothing running.
    public func cleanUp(device: SimulatorDevice) async {
    }

    /// The Xcode projects and workspaces in a folder or the folder inside it ("ios/App.xcodeproj"),
    /// sorted by path. A workspace hides the project of the same name beside it (CocoaPods'
    /// pairs), since the workspace is what builds.
    public static func projects(in folder: URL) -> [URL] {
        let root = folder.standardizedFileURL
        let skipped: Set<String> = ["Pods", "DerivedData", "build", "node_modules", "Carthage"]
        var found: [URL] = []

        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                        options: [.skipsHiddenFiles, .skipsPackageDescendants])

        while let url = enumerator?.nextObject() as? URL {
            if skipped.contains(url.lastPathComponent) {
                enumerator?.skipDescendants()
                continue
            }

            if AdeptFile.isXcodeProject(url: url) {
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

    /// The schemes in a project or workspace.
    public static func schemes(project: URL) async throws -> [String] {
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
    ///   - device: the simulator to build for; only asked for when a build is needed.
    ///   - step: what the build is doing, as it changes.
    public static func testList(project: URL, scheme: String, refresh: Bool, device: () async throws -> SimulatorDevice,
                                step: @escaping @Sendable (String) -> Void) async throws -> TestListResult {
        let inputs = UITestInputs.find(project: project, scheme: scheme)
        let xcodeVersion = await AdeptVersion.xcode()
        let saved = TestListStore.load(project: project, scheme: scheme)
        let (fingerprint, hashes) = inputs.fingerprint(xcodeVersion: xcodeVersion, known: saved?.hashes ?? [:])

        if !refresh, let saved, saved.fingerprint == fingerprint {
            return TestListResult(tests: saved.tests, inputs: inputs, wasSaved: true)
        }

        let tests = try await Self.tests(project: project, scheme: scheme, device: try await device(), step: step)
        TestListStore.save(record: TestListRecord(project: project.standardizedFileURL.path, scheme: scheme, tests: tests,
                                                  fingerprint: fingerprint, hashes: hashes, listed: Date()))
        return TestListResult(tests: tests, inputs: inputs, wasSaved: false)
    }

    /// Every test a scheme runs, as -only-testing identifiers ("Target/Class/testMethod"). Listing
    /// needs the tests built for a real simulator, so this builds them first.
    ///
    /// - Parameter step: what the build is doing, as it changes ("Compiling JourneyUITests.swift").
    public static func tests(project: URL, scheme: String, device: SimulatorDevice,
                             step: @escaping @Sendable (String) -> Void = { text in }) async throws -> [String] {
        let common = Self.projectArguments(project: project, scheme: scheme) + ["-destination", "id=\(device.udid)"]
        let build = StreamingProcess(executable: "/usr/bin/xcrun", arguments: ["xcodebuild", "build-for-testing"] + common)
        let output = OutputTail()

        try build.start { line in
            output.add(line: line)

            // Reported only when it changes: xcodebuild prints some tasks more than once.
            if let described = BuildStep.describe(line: line), output.isNew(step: described) {
                step(described)
            }
        }

        if await build.wait() != 0 {
            throw XCUITestError.buildFailed(output.text())
        }

        // Written to a file: on standard output the list is mixed with xcodebuild's own messages.
        let listFile = FileManager.default.temporaryDirectory.appendingPathComponent("adept-tests-\(UUID().uuidString).json")

        defer {
            try? FileManager.default.removeItem(at: listFile)
        }

        try await Shell.run(executable: "/usr/bin/xcrun", arguments: [
            "xcodebuild", "test-without-building", "-enumerate-tests", "-test-enumeration-format", "json",
            "-test-enumeration-style", "hierarchical", "-test-enumeration-output-path", listFile.path
        ] + common)

        return try Self.tests(enumeration: String(decoding: try Data(contentsOf: listFile), as: UTF8.self))
    }

    /// The tests in `-enumerate-tests` JSON (hierarchical).
    static func tests(enumeration output: String) throws -> [String] {
        let list: TestEnumeration

        do {
            list = try JSONDecoder().decode(TestEnumeration.self, from: Data(output.utf8))
        } catch {
            throw XCUITestError.listFailed("xcodebuild's list of tests couldn't be read.")
        }

        if let error = list.errors.first {
            throw XCUITestError.listFailed(error)
        }

        var tests: [String] = []

        // Plan → target → class → test. Method names come with parentheses: "testJourney()".
        func collect(node: TestNode, path: [String]) {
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

    private static func projectArguments(project: URL, scheme: String) -> [String] {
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
        let children: [TestNode]?
    }
}

/// A scheme's tests, and what decides them.
public struct TestListResult: Sendable {
    public var tests: [String]

    /// The files to watch: when one changes, the list may have too.
    public var inputs: UITestInputs

    /// Whether the list is the saved one (nothing that decides it has changed), not a new build.
    public var wasSaved: Bool
}

/// What xcodebuild is doing, in words, from the lines it prints as it starts each task
/// ("SwiftCompile normal arm64 /…/JourneyUITests.swift (in target 'GesturesUITests' …)").
enum BuildStep {

    static func describe(line: String) -> String? {
        guard let space = line.firstIndex(of: " ") else {
            return nil
        }

        let task = line[..<space]
        let target = Self.target(line: line)

        switch task {
        case "SwiftCompile", "CompileC":
            // The file being compiled, if the line names one; otherwise its target.
            let file = line.split(separator: " ").first { word in
                return word.hasSuffix(".swift") || word.hasSuffix(".m") || word.hasSuffix(".c")
            }

            if let file {
                return "Compiling \(URL(fileURLWithPath: String(file)).lastPathComponent)"
            }

            return target.map { name in
                return "Compiling \(name)"
            }

        case "SwiftExplicitDependencyGeneratePcm", "SwiftExplicitDependencyCompileModuleFromInterface":
            return "Preparing system modules"

        case "CompileAssetCatalog", "CompileAssetCatalogVariant":
            return "Compiling assets"

        case "Ld":
            return target.map { name in
                return "Linking \(name)"
            }

        case "CodeSign":
            return target.map { name in
                return "Signing \(name)"
            }

        default:
            return nil
        }
    }

    /// "Gestures" from "(in target 'Gestures' from project 'Gestures')".
    private static func target(line: String) -> String? {
        guard let start = line.range(of: "(in target '") else {
            return nil
        }

        let rest = line[start.upperBound...]
        return rest.firstIndex(of: "'").map { end in
            return String(rest[..<end])
        }
    }
}

/// The last lines of a process's output, for an error message.
final class OutputTail: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    private var lastStep: String?

    /// Whether a build step differs from the last one, remembering it.
    func isNew(step: String) -> Bool {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        let isNew = step != self.lastStep
        self.lastStep = step
        return isNew
    }

    func add(line: String) {
        self.lock.lock()
        self.lines.append(line)

        if self.lines.count > 20 {
            self.lines.removeFirst()
        }

        self.lock.unlock()
    }

    func text() -> String {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.lines.joined(separator: "\n")
    }
}
