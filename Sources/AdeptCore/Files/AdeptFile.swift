//
//  AdeptFile.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// Everything in an Adept file (`<name>.adept.json`). Files are always written in full, so every
/// setting is visible; a file missing settings still loads, with defaults for what's missing.
public struct AdeptSettings: Equatable, Codable, Sendable {

    /// The file format's version.
    public var adept: Int = AdeptFile.formatVersion

    /// What runs the take: "maestro" (a flow), "xcuitest" (a UI test) or "manual" (touches made
    /// by hand in the Simulator).
    public var runner: RunnerKind = .maestro

    /// For Maestro: the flow to run, relative to the Adept file.
    public var flow: String = ""

    /// For XCUITest: the Xcode project or workspace, relative to the Adept file.
    public var project: String = ""

    /// For XCUITest: the scheme that builds the tests.
    public var scheme: String = ""

    /// For XCUITest: what to run, as xcodebuild's -only-testing takes it: a test
    /// ("AppUITests/PreviewTests/testPreview"), a class or a whole test target.
    public var test: String = ""

    /// Where takes go. "~" is the home folder; a relative path is relative to the Adept file.
    public var takesFolder: String = ""

    /// Video pixels per screen point. 0 works it out from the simulator.
    public var scale: Double = 0

    public var style = TouchStyle()

    public init() {
    }
}

/// The kinds of runner an Adept file can name.
public enum RunnerKind: String, Codable, Sendable {
    case maestro
    case xcuitest
    case manual
}

extension AdeptSettings {

    /// Whether two sets of settings draw touches the same way (only the style does; the flow,
    /// folder and scale don't change how a take renders).
    public func rendersSameAs(other: AdeptSettings) -> Bool {
        return self.style == other.style
    }
}

public enum AdeptFileError: Error, CustomStringConvertible {
    case unreadable(URL, String)
    case badSetting(URL, String, String)
    case newerFormat(URL, Int)
    case missingFlow(URL, String)
    case missingProject(URL, String)
    case notAFlow(URL)
    case notFound(URL)
    case workspaceConfig(URL)

    public var description: String {
        switch self {
        case .unreadable(let url, let detail):
            return "\(url.path) isn't valid JSON: \(detail)"

        case .badSetting(let url, let setting, let detail):
            return "\(url.path): the setting \"\(setting)\" \(detail)"

        case .newerFormat(let url, let version):
            return "\(url.path) is format \(version), from a newer Adept. Update Adept to use it."

        case .missingFlow(let url, let flow):
            return "\(url.path): the flow \"\(flow)\" doesn't exist. \"flow\" is relative to the Adept file."

        case .missingProject(let url, let project):
            return "\(url.path): the project \"\(project)\" doesn't exist. \"project\" is relative to the Adept file."

        case .notAFlow(let url):
            return "\(url.path) isn't a flow (.yaml or .yml), an Xcode project or workspace, or an Adept file (.adept.json)."

        case .notFound(let url):
            return "\(url.path) doesn't exist."

        case .workspaceConfig(let url):
            return "\(url.lastPathComponent) is the Maestro workspace's settings, not a flow. Pick one of the workspace's flows (a .yaml file with the steps to run), or the workspace folder."
        }
    }
}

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

        case .manual:
            return ManualRunner(file: self)
        }
    }

    public var projectURL: URL {
        return URL(fileURLWithPath: self.settings.project, relativeTo: self.url.deletingLastPathComponent()).standardizedFileURL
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
        let data: Data

        do {
            data = try Data(contentsOf: url)
        } catch {
            throw AdeptFileError.notFound(url)
        }

        let object: Any

        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw AdeptFileError.unreadable(url, Self.reason(error: error))
        }

        guard let written = object as? [String: Any] else {
            throw AdeptFileError.unreadable(url, "it should be a JSON object ({ ... }).")
        }

        if let version = written["adept"] as? Int, version > Self.formatVersion {
            throw AdeptFileError.newerFormat(url, version)
        }

        // A file from an older Adept is upgraded here, and saved in the new format next time.
        let user = Upgrades.upgrade(settings: written)

        // Fill in what the file leaves out by laying it over a full file of defaults, so
        // decoding (synthesized Codable) always sees every setting.
        let defaults = try Self.jsonObject(settings: Self.defaultSettings(url: url))
        var unknown: [String] = []
        let merged = Self.merge(user: user, over: defaults, path: "", unknown: &unknown)
        let settings: AdeptSettings

        do {
            let mergedData = try JSONSerialization.data(withJSONObject: merged)
            settings = try JSONDecoder().decode(AdeptSettings.self, from: mergedData)
        } catch let error as DecodingError {
            let (setting, detail) = Self.describe(error: error)
            throw AdeptFileError.badSetting(url, setting, detail)
        }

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

    /// The Adept file for a UI test: named after the test (or class, or target), beside the
    /// project.
    public static func url(forTest test: String, project: URL) -> URL {
        let name = test.split(separator: "/").last.map { part in
            return String(part)
        } ?? "UITests"
        return project.deletingLastPathComponent().appendingPathComponent(name + Self.fileExtension)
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

    /// A new Adept file for a flow, with every setting at its default. Not saved.
    public static func makeNew(flow: URL) -> AdeptFile {
        let url = Self.url(forFlow: flow)
        var settings = Self.defaultSettings(url: url)
        settings.flow = flow.lastPathComponent
        return AdeptFile(url: url, settings: settings)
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

    private static func jsonObject(settings: AdeptSettings) throws -> [String: Any] {
        let data = try JSONEncoder().encode(settings)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    /// Settings saved by an earlier version (in a take's record), upgraded, with any settings
    /// added since filled in from the defaults, so they still decode.
    static func filledIn(settings: [String: Any]) -> [String: Any] {
        let upgraded = Upgrades.upgrade(settings: settings)

        guard let defaults = try? Self.jsonObject(settings: AdeptSettings()) else {
            return upgraded
        }

        var unknown: [String] = []
        return Self.merge(user: upgraded, over: defaults, path: "", unknown: &unknown)
    }

    /// The user's values laid over the defaults, recursively. Keys the defaults don't have are
    /// collected in `unknown`.
    private static func merge(user: [String: Any], over defaults: [String: Any], path: String, unknown: inout [String]) -> [String: Any] {
        var merged = defaults

        for (key, value) in user {
            let keyPath = path.isEmpty ? key : "\(path).\(key)"

            guard let defaultValue = defaults[key] else {
                unknown.append(keyPath)
                continue
            }

            if let userObject = value as? [String: Any], let defaultObject = defaultValue as? [String: Any] {
                merged[key] = Self.merge(user: userObject, over: defaultObject, path: keyPath, unknown: &unknown)
            } else {
                merged[key] = value
            }
        }

        return merged
    }

    private static func describe(error: DecodingError) -> (String, String) {
        switch error {
        case .typeMismatch(let type, let context):
            return (Self.path(context: context), "should be \(Self.typeName(type: type)).")

        case .valueNotFound(let type, let context):
            return (Self.path(context: context), "should be \(Self.typeName(type: type)), not null.")

        case .keyNotFound(let key, let context):
            return (Self.path(context: context, key: key), "is missing.")

        case .dataCorrupted(let context):
            return (Self.path(context: context), "has a value Adept doesn't know: \(context.debugDescription)")

        @unknown default:
            return ("?", String(describing: error))
        }
    }

    private static func path(context: DecodingError.Context, key: CodingKey? = nil) -> String {
        var keys = context.codingPath

        if let key {
            keys.append(key)
        }

        return keys.map { key in
            return key.intValue.map { index in
                return "[\(index)]"
            } ?? key.stringValue
        }.joined(separator: ".")
    }

    private static func typeName(type: Any.Type) -> String {
        switch type {
        case is Bool.Type:
            return "true or false"

        case is Int.Type:
            return "a whole number"

        case is Double.Type:
            return "a number"

        case is String.Type:
            return "text in quotes"

        default:
            return "a \(type)"
        }
    }

    private static func reason(error: Error) -> String {
        let nsError = error as NSError
        return (nsError.userInfo[NSDebugDescriptionErrorKey] as? String) ?? nsError.localizedDescription
    }
}
