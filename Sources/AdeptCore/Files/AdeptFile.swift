//
//  AdeptFile.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// An Adept file on disk: what to run, where takes go, and how touches look.
public struct AdeptFile: Equatable, Sendable {
    public static let formatVersion = 5
    public static let fileExtension = ".adept.json"

    public var url: URL
    public var settings: AdeptSettings

    /// Settings in the file that Adept doesn't know (likely typos), as "style.colr".
    public var unknownSettings: [String] = []

    /// The file's name without ".adept.json".
    public var name: String {
        return Self.name(of: self.url)
    }

    public var flowURL: URL {
        return URL(fileURLWithPath: self.settings.flow, relativeTo: self.url.deletingLastPathComponent()).standardizedFileURL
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
        return URL(fileURLWithPath: self.settings.project, relativeTo: self.url.deletingLastPathComponent()).standardizedFileURL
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

    public var takesFolderURL: URL {
        let expanded = NSString(string: self.settings.takesFolder).expandingTildeInPath
        return URL(fileURLWithPath: expanded, relativeTo: self.url.deletingLastPathComponent()).standardizedFileURL
    }

    public init(url: URL, settings: AdeptSettings) {
        self.url = url
        self.settings = settings
    }

    /// Reads an Adept file. Missing settings get their defaults; a bad value is an error that
    /// names the setting and the file.
    public static func load(url: URL) throws -> AdeptFile {
        guard let data = try? Data(contentsOf: url) else {
            throw AdeptFileError.notFound(url)
        }

        let (settings, unknown) = try AdeptFileParser.parse(data: data, url: url, defaults: Self.defaultSettings(url: url))
        var file = AdeptFile(url: url, settings: settings)
        file.unknownSettings = unknown
        try file.validate()
        return file
    }

    /// The Adept file for a flow: `<flow name>.adept.json` beside it.
    public static func url(forFlow flow: URL) -> URL {
        let name = flow.deletingPathExtension().lastPathComponent
        return flow.deletingLastPathComponent().appendingPathComponent(name + Self.fileExtension)
    }

    public static func isAdeptFile(url: URL) -> Bool {
        return url.lastPathComponent.hasSuffix(Self.fileExtension)
    }

    public static func isFlow(url: URL) -> Bool {
        return ["yaml", "yml"].contains(url.pathExtension.lowercased())
    }

    public static func isXcodeProject(url: URL) -> Bool {
        return ["xcodeproj", "xcworkspace"].contains(url.pathExtension.lowercased())
    }

    /// The Adept file for a UI test (or a class, or a whole target), beside the project. It's named
    /// after the test: `testLaunch.adept.json`. Classes often have tests with the same name, so when
    /// that file is another test's, the name gets longer until it's free or this test's own:
    /// `LoginTests-testLaunch`, then with the target, then with the project.
    public static func url(forTest test: String, project: URL) -> URL {
        let parts = [project.deletingPathExtension().lastPathComponent] + test.split(separator: "/").map { part in
            return String(part)
        }
        let names = parts.indices.reversed().map { index in
            return parts[index...].joined(separator: "-")
        }

        return Self.url(names: names, folder: project.deletingLastPathComponent()) { file in
            return file.settings.runner == .xcuitest && file.settings.test == test && file.projectURL == project.standardizedFileURL
        }
    }

    /// The Adept file for an Android test (or a class), in the Gradle project's folder, named the way a
    /// UI test's is: `journey.adept.json`, or longer if that's another test's.
    public static func url(forAndroidTest test: String, module: String, project: URL) -> URL {
        let shortName = Self.shortName(androidTest: test)
        let className = String(test.prefix { character in
            return character != "#"
        }.split(separator: ".").last ?? "")
        let fullName = test.replacingOccurrences(of: "#", with: "-")
        let moduleName = module.split(separator: ":").joined(separator: "-")
        let names = [shortName, className == shortName ? shortName : "\(className)-\(shortName)", fullName, "\(moduleName)-\(fullName)"]

        return Self.url(names: names, folder: project) { file in
            return file.settings.runner == .instrumented && file.settings.test == test && file.settings.module == module && file.projectURL.path == project.standardizedFileURL.path
        }
    }

    /// An Android test's own name, or its class's: "journey" for "com.example.app.JourneyTest#journey".
    private static func shortName(androidTest test: String) -> String {
        let separator: Character = test.contains("#") ? "#" : "."
        return test.split(separator: separator).last.map { name in
            return String(name)
        } ?? test
    }

    /// The first of these names whose Adept file is free, or is already this test's (or the last, if
    /// none is). A file that can't be read counts as this test's: it likely is, and opening it says
    /// what's wrong with it.
    private static func url(names: [String], folder: URL, isOwn: (AdeptFile) -> Bool) -> URL {
        let urls = names.map { name in
            return folder.appendingPathComponent(name + Self.fileExtension)
        }

        return urls.first { url in
            return (try? Self.load(url: url)).map(isOwn) ?? true
        } ?? urls[urls.count - 1]
    }

    /// A new Adept file for recording by hand, named `name`, with every setting at its default:
    /// `<folder>/<name>.adept.json`, its takes beside it in `<folder>`. Not saved.
    public static func makeManual(name: String, folder: URL) -> AdeptFile {
        let url = folder.appendingPathComponent(name + Self.fileExtension)
        var settings = Self.defaultSettings(url: url)
        settings.runner = .manual
        settings.takesFolder = "."
        return AdeptFile(url: url, settings: settings)
    }

    /// A new Adept file for a UI test, with every setting at its default. Not saved.
    public static func makeNew(project: URL, scheme: String, test: String) -> AdeptFile {
        let url = Self.url(forTest: test, project: project)
        var settings = Self.defaultSettings(url: url)
        settings.runner = .xcuitest
        settings.project = project.lastPathComponent
        settings.scheme = scheme
        settings.test = test
        return AdeptFile(url: url, settings: settings)
    }

    /// A new Adept file for an Android test, with every setting at its default. Not saved.
    public static func makeNew(gradleProject project: URL, module: String, variant: String, test: String) -> AdeptFile {
        let url = Self.url(forAndroidTest: test, module: module, project: project)
        var settings = Self.defaultSettings(url: url)
        settings.runner = .instrumented
        settings.project = "."
        settings.module = module
        settings.variant = variant
        settings.test = test
        return AdeptFile(url: url, settings: settings)
    }

    /// A new Adept file for a flow, with every setting at its default. Not saved.
    public static func makeNew(flow: URL) -> AdeptFile {
        let url = Self.url(forFlow: flow)
        var settings = Self.defaultSettings(url: url)
        settings.flow = flow.lastPathComponent
        return AdeptFile(url: url, settings: settings)
    }

    /// The file already saved where this new one would go, or nil if there's none. It keeps its own
    /// settings, except the scheme or build variant asked for this time, which is saved in it.
    public func existing() throws -> AdeptFile? {
        guard FileManager.default.fileExists(atPath: self.url.path) else {
            return nil
        }

        var file = try Self.load(url: self.url)

        if file.settings.scheme != self.settings.scheme || file.settings.variant != self.settings.variant {
            file.settings.scheme = self.settings.scheme
            file.settings.variant = self.settings.variant
            try file.save()
        }

        return file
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
        if self.settings.adept < 1 {
            throw AdeptFileError.badSetting(self.url, "adept", "should be \(Self.formatVersion).")
        }

        switch self.settings.runner {
        case .maestro:
            if self.settings.flow.isEmpty {
                throw AdeptFileError.badSetting(self.url, "flow", "is missing. It's the path to a Maestro flow, relative to this file.")
            }

        case .xcuitest:
            if self.settings.project.isEmpty {
                throw AdeptFileError.badSetting(self.url, "project", "is missing. It's the path to the Xcode project or workspace, relative to this file.")
            }

            if self.settings.scheme.isEmpty {
                throw AdeptFileError.badSetting(self.url, "scheme", "is missing. It's the scheme that builds the UI tests.")
            }

            if self.settings.test.isEmpty {
                throw AdeptFileError.badSetting(self.url, "test", "is missing. It's the UI test to run, like \"AppUITests/PreviewTests/testPreview\".")
            }

        case .instrumented:
            if self.settings.project.isEmpty {
                throw AdeptFileError.badSetting(self.url, "project", "is missing. It's the path to the Gradle project's folder (the one with gradlew), relative to this file.")
            }

            if self.settings.module.isEmpty {
                throw AdeptFileError.badSetting(self.url, "module", "is missing. It's the Gradle module with the test, like \":app\".")
            }

            if self.settings.variant.isEmpty {
                throw AdeptFileError.badSetting(self.url, "variant", "is missing. It's the build variant to test, like \"debug\".")
            }

            if self.settings.test.isEmpty {
                throw AdeptFileError.badSetting(self.url, "test", "is missing. It's the Android test to run, like \"com.example.app.JourneyTest#journey\".")
            }

        case .manual:
            break
        }

        if RGBColor(hex: self.settings.style.color) == nil {
            throw AdeptFileError.badSetting(self.url, "style.color", "should be a color like \"#FF8800\" (or \"#FF880080\", half opaque), not \"\(self.settings.style.color)\".")
        }

        if self.settings.scale < 0 {
            throw AdeptFileError.badSetting(self.url, "scale", "can't be negative (0 means automatic).")
        }

        if self.settings.style.touchSize <= 0 {
            throw AdeptFileError.badSetting(self.url, "style.touchSize", "should be more than 0.")
        }
    }

    /// Checks that the project exists and is an Xcode project or workspace.
    public func checkProject() throws {
        if !Self.isXcodeProject(url: self.projectURL) || !FileManager.default.fileExists(atPath: self.projectURL.path) {
            throw AdeptFileError.missingProject(self.url, self.settings.project)
        }
    }

    /// Checks that the flow exists and is a flow.
    public func checkFlow() throws {
        if MaestroWorkspace.isConfig(url: self.flowURL) {
            throw AdeptFileError.workspaceConfig(self.flowURL)
        }

        if !FileManager.default.fileExists(atPath: self.flowURL.path) {
            throw AdeptFileError.missingFlow(self.url, self.settings.flow)
        }
    }

    static func name(of url: URL) -> String {
        let fileName = url.lastPathComponent

        if fileName.hasSuffix(Self.fileExtension) {
            return String(fileName.dropLast(Self.fileExtension.count))
        }

        return url.deletingPathExtension().lastPathComponent
    }

    /// Defaults for a file at `url`: takes go to `~/Movies/Adept/<file name>`.
    static func defaultSettings(url: URL) -> AdeptSettings {
        var settings = AdeptSettings()
        settings.takesFolder = "~/Movies/Adept/\(Self.name(of: url))"
        return settings
    }
}
