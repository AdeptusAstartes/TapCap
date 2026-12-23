//
//  TapCapFile.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation

/// A TapCap file on disk: a project's settings. It says where the project is and where its takes go, how
/// touches look, and which of the project's tests was picked last. A file can also be for one flow or
/// test only, or for touches made by hand; then it names no `workspace`.
public struct TapCapFile: Equatable, Sendable {
    public static let formatVersion = 8
    /// A project file's ending. It's JSON inside, and the app declares the type as JSON, so editors and Git
    /// treat it as text; its own ending makes it a project in the Finder, which opens it in TapCap.
    public static let fileExtension = ".tapcap"

    /// How project files ended before they had a type of their own. They still open, and the app renames
    /// them (`ProjectFileManager.renamingOldFile`).
    public static let oldFileExtension = ".tapcap.json"

    public var url: URL
    public var settings: TapCapSettings

    /// Settings in the file that TapCap doesn't know (likely typos), as "style.colr".
    public var unknownSettings: [String] = []

    /// The file's name without ".tapcap".
    public var name: String {
        return Self.name(of: self.url)
    }

    public var flowURL: URL {
        return self.resolve(path: self.settings.flow)
    }

    /// What runs this file's test during a take.
    public var runner: any TestRunner {
        switch self.settings.runner {
        case .maestro:
            return MaestroRunner(file: self)

        case .xcuitest:
            return XCUITestRunner(file: self)

        case .instrumented:
            return InstrumentedTestRunner(project: self.projectURL, module: self.settings.module, variant: self.settings.variant, test: self.settings.test)

        case .manual:
            return ManualRunner(file: self)
        }
    }

    public var projectURL: URL {
        return self.resolve(path: self.settings.project)
    }

    /// The flow, or the project with the test; nil for touches made by hand.
    public var targetURL: URL? {
        switch self.settings.runner {
        case .maestro:
            return self.flowURL

        case .xcuitest, .instrumented:
            return self.projectURL

        case .manual:
            return nil
        }
    }

    /// What the take runs, for showing: the flow's or the test's name.
    public var targetName: String {
        switch self.settings.runner {
        case .maestro:
            return self.flowURL.deletingPathExtension().lastPathComponent

        case .xcuitest:
            return self.settings.test.split(separator: "/").last.map { name in
                return String(name)
            } ?? self.settings.test

        case .instrumented:
            return Self.shortName(androidTest: self.settings.test)

        case .manual:
            return self.name
        }
    }

    /// The project: the folder, Xcode project, or flow that was opened. Nil for a file that only has one
    /// thing to run.
    public var workspaceURL: URL? {
        if self.settings.workspace.isEmpty {
            return nil
        }

        return self.resolve(path: self.settings.workspace)
    }

    /// Whether there's something to run. A project's file has nothing until one of its tests is picked.
    public var hasTest: Bool {
        switch self.settings.runner {
        case .maestro:
            return !self.settings.flow.isEmpty

        case .xcuitest, .instrumented:
            return !self.settings.test.isEmpty

        case .manual:
            return true
        }
    }

    /// Where the takes of the test go. In a project each test has a folder of its own.
    public var takesFolderURL: URL {
        guard let name = self.takesName else {
            return self.allTakesFolderURL
        }

        return self.allTakesFolderURL.appendingPathComponent(name)
    }

    /// The folder all of the file's takes are in.
    public var allTakesFolderURL: URL {
        return self.resolve(path: self.settings.takesFolder)
    }

    /// The name of the picked test's folder of takes, or nil for a file that has only one thing to run:
    /// a flow's path in the project, or a test's class and name.
    private var takesName: String? {
        guard let workspace = self.workspaceURL, self.hasTest else {
            return nil
        }

        switch self.settings.runner {
        case .maestro:
            if self.flowURL == workspace {
                return nil
            }

            let path = self.flowURL.deletingPathExtension().path
            let isInside = path.hasPrefix(workspace.path + "/")
            return isInside ? path.dropFirst(workspace.path.count + 1).replacingOccurrences(of: "/", with: "-") : self.targetName

        case .xcuitest:
            return self.settings.test.split(separator: "/").suffix(2).joined(separator: "-")

        case .instrumented:
            return (self.settings.test.split(separator: ".").last ?? "").replacingOccurrences(of: "#", with: "-")

        case .manual:
            return nil
        }
    }

    public init(url: URL, settings: TapCapSettings) {
        self.url = url
        self.settings = settings
    }

    /// Reads a TapCap file. Missing settings get their defaults; a bad value is an error that
    /// names the setting and the file.
    public static func load(url: URL) throws -> TapCapFile {
        guard let data = try? Data(contentsOf: url) else {
            throw TapCapFileError.notFound(url)
        }

        let (settings, unknown) = try TapCapFileParser.parse(data: data, url: url, defaults: Self.defaultSettings(url: url))
        var file = TapCapFile(url: url, settings: settings)
        file.unknownSettings = unknown
        try file.validate()
        return file
    }

    /// Where a flow's own TapCap file would be: `<flow name>.tapcap.json` beside it. TapCap made these before
    /// projects had a file, and still uses the ones that are there.
    public static func url(forFlow flow: URL) -> URL {
        let name = flow.deletingPathExtension().lastPathComponent
        return flow.deletingLastPathComponent().appendingPathComponent(name + Self.oldFileExtension)
    }

    public static func isTapCapFile(url: URL) -> Bool {
        return url.lastPathComponent.hasSuffix(Self.fileExtension) || url.lastPathComponent.hasSuffix(Self.oldFileExtension)
    }

    public static func isFlow(url: URL) -> Bool {
        return ["yaml", "yml"].contains(url.pathExtension.lowercased())
    }

    public static func isXcodeProject(url: URL) -> Bool {
        return ["xcodeproj", "xcworkspace"].contains(url.pathExtension.lowercased())
    }

    /// A new file for a project, with every setting at its default and nothing picked. Not saved.
    public static func makeProject(workspace: URL, runner: RunnerKind, url: URL, takesFolder: URL) -> TapCapFile {
        var file = TapCapFile(url: url, settings: TapCapSettings())
        file.settings.runner = runner
        file.settings.workspace = file.path(to: workspace)
        file.settings.takesFolder = Self.abbreviated(path: takesFolder)
        return file
    }

    /// A new file for recording touches made by hand, with every setting at its default. Not saved.
    public static func makeManual(url: URL, takesFolder: URL) -> TapCapFile {
        var file = TapCapFile(url: url, settings: TapCapSettings())
        file.settings.runner = .manual
        file.settings.takesFolder = Self.abbreviated(path: takesFolder)
        return file
    }

    // MARK: - Picking a test
    /// The file with a flow picked. Everything but what to run stays as it is.
    public func picking(flow: URL) -> TapCapFile {
        var file = self.pickingNothing()
        file.settings.runner = .maestro
        file.settings.flow = file.path(to: flow)
        return file
    }

    /// The file with a UI test (or a class, or a whole target) picked.
    public func picking(test: String, scheme: String, project: URL) -> TapCapFile {
        var file = self.pickingNothing()
        file.settings.runner = .xcuitest
        file.settings.project = file.path(to: project)
        file.settings.scheme = scheme
        file.settings.test = test
        return file
    }

    /// The file with an Android test (or a class) picked.
    public func picking(androidTest test: String, module: String, variant: String, project: URL) -> TapCapFile {
        var file = self.pickingNothing()
        file.settings.runner = .instrumented
        file.settings.project = file.path(to: project)
        file.settings.module = module
        file.settings.variant = variant
        file.settings.test = test
        return file
    }

    /// The file with another kind of test chosen for the project, and so none picked yet.
    public func choosing(runner: RunnerKind) -> TapCapFile {
        if self.settings.runner == runner {
            return self
        }

        var file = self.pickingNothing()
        file.settings.runner = runner
        return file
    }

    /// The file with no test picked, as a new project's is.
    public func pickingNothing() -> TapCapFile {
        var file = self
        file.settings.flow = ""
        file.settings.project = ""
        file.settings.scheme = ""
        file.settings.module = ""
        file.settings.variant = ""
        file.settings.test = ""
        return file
    }

    // MARK: - Moving
    /// The file as it would be somewhere else: what it points to stays the same. Not saved.
    public func moved(to url: URL, takesFolder: URL) -> TapCapFile {
        var file = self
        file.url = url
        file.settings.takesFolder = Self.abbreviated(path: takesFolder)

        if let workspace = self.workspaceURL {
            file.settings.workspace = file.path(to: workspace)
        }

        if !self.settings.flow.isEmpty {
            file.settings.flow = file.path(to: self.flowURL)
        }

        if !self.settings.project.isEmpty {
            file.settings.project = file.path(to: self.projectURL)
        }

        return file
    }

    // MARK: - Paths
    /// How the file refers to something else. What's in its folder, or below it, is relative ("maestro"), so
    /// the file and what it refers to can move together, to a teammate's Mac or anywhere: a file kept in an
    /// app's repository works in every clone. Anything else is the full path, so the file can move on its own,
    /// with "~" for the home folder: it works for whoever opens it, and a shared file doesn't carry its
    /// author's user name.
    private func path(to target: URL) -> String {
        let folder = self.url.deletingLastPathComponent().standardizedFileURL.pathComponents
        let target = target.standardizedFileURL

        guard target.pathComponents.starts(with: folder) else {
            return Self.abbreviated(path: target)
        }

        let inside = target.pathComponents.dropFirst(folder.count)
        return inside.isEmpty ? "." : inside.joined(separator: "/")
    }

    /// Where a path in the file points: relative to the file's folder, or from "~" or "/".
    private func resolve(path: String) -> URL {
        let expanded = NSString(string: path).expandingTildeInPath
        return URL(fileURLWithPath: expanded, relativeTo: self.url.deletingLastPathComponent()).standardizedFileURL
    }

    /// "~/Movies/TapCap/App" rather than the home folder's full path.
    private static func abbreviated(path url: URL) -> String {
        return NSString(string: url.path).abbreviatingWithTildeInPath
    }

    // MARK: - Names
    /// An Android test's own name, or its class's: "journey" for "com.example.app.JourneyTest#journey".
    private static func shortName(androidTest test: String) -> String {
        let separator: Character = test.contains("#") ? "#" : "."
        return test.split(separator: separator).last.map { name in
            return String(name)
        } ?? test
    }

    /// Writes every setting, pretty-printed with keys in a fixed (alphabetical) order.
    public func save() throws {
        try self.encoded().write(to: self.url, options: .atomic)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(self.settings)
        data.append(10)
        return data
    }

    /// Checks what decoding can't: the format version, the flow, the color.
    public func validate() throws {
        if self.settings.tapcap < 1 {
            throw TapCapFileError.badSetting(self.url, "tapcap", "should be \(Self.formatVersion).")
        }

        try self.validateTest()

        if RGBColor(hex: self.settings.style.color) == nil {
            throw TapCapFileError.badSetting(self.url, "style.color", "should be a color like \"#FF8800\" (or \"#FF880080\", half opaque), not \"\(self.settings.style.color)\".")
        }

        if self.settings.scale < 0 {
            throw TapCapFileError.badSetting(self.url, "scale", "can't be negative (0 means automatic).")
        }

        if self.settings.style.touchSize <= 0 {
            throw TapCapFileError.badSetting(self.url, "style.touchSize", "should be more than 0.")
        }
    }

    /// Checks that the test is named in full. A project can have none picked yet.
    private func validateTest() throws {
        if self.workspaceURL != nil && !self.hasTest {
            return
        }

        switch self.settings.runner {
        case .maestro:
            if self.settings.flow.isEmpty {
                throw TapCapFileError.badSetting(self.url, "flow", "is missing. It's the path to a Maestro flow, relative to this file.")
            }

        case .xcuitest:
            if self.settings.project.isEmpty {
                throw TapCapFileError.badSetting(self.url, "project", "is missing. It's the path to the Xcode project or workspace, relative to this file.")
            }

            if self.settings.scheme.isEmpty {
                throw TapCapFileError.badSetting(self.url, "scheme", "is missing. It's the scheme that builds the UI tests.")
            }

            if self.settings.test.isEmpty {
                throw TapCapFileError.badSetting(self.url, "test", "is missing. It's the UI test to run, like \"AppUITests/PreviewTests/testPreview\".")
            }

        case .instrumented:
            if self.settings.project.isEmpty {
                throw TapCapFileError.badSetting(self.url, "project", "is missing. It's the path to the Gradle project's folder (the one with gradlew), relative to this file.")
            }

            if self.settings.module.isEmpty {
                throw TapCapFileError.badSetting(self.url, "module", "is missing. It's the Gradle module with the test, like \":app\".")
            }

            if self.settings.variant.isEmpty {
                throw TapCapFileError.badSetting(self.url, "variant", "is missing. It's the build variant to test, like \"debug\".")
            }

            if self.settings.test.isEmpty {
                throw TapCapFileError.badSetting(self.url, "test", "is missing. It's the Android test to run, like \"com.example.app.JourneyTest#journey\".")
            }

        case .manual:
            break
        }
    }

    /// Checks that the project exists and is an Xcode project or workspace.
    public func checkProject() throws {
        if !Self.isXcodeProject(url: self.projectURL) || !FileManager.default.fileExists(atPath: self.projectURL.path) {
            throw TapCapFileError.missingProject(self.url, self.settings.project)
        }
    }

    /// Checks that the flow exists and is a flow.
    public func checkFlow() throws {
        if self.settings.flow.isEmpty {
            throw TapCapFileError.nothingPicked(self.url)
        }

        if MaestroWorkspace.isConfig(url: self.flowURL) {
            throw TapCapFileError.workspaceConfig(self.flowURL)
        }

        if !FileManager.default.fileExists(atPath: self.flowURL.path) {
            throw TapCapFileError.missingFlow(self.url, self.settings.flow)
        }
    }

    static func name(of url: URL) -> String {
        let fileName = url.lastPathComponent

        for ending in [Self.oldFileExtension, Self.fileExtension] {
            if fileName.hasSuffix(ending) {
                return String(fileName.dropLast(ending.count))
            }
        }

        return url.deletingPathExtension().lastPathComponent
    }

    /// Defaults for a file at `url`: takes go to `~/Movies/TapCap/<file name>`.
    static func defaultSettings(url: URL) -> TapCapSettings {
        var settings = TapCapSettings()
        settings.takesFolder = "~/Movies/TapCap/\(Self.name(of: url))"
        return settings
    }
}
