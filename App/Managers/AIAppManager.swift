//
//  AIAppManager.swift
//  TapCap
//
//  Created on 12/22/26.
//

import AppKit
import TapCapCore

/// An AI agent that TapCap can add itself to.
enum AIApp: CaseIterable {
    case claudeDesktop

    /// The ChatGPT app and the Codex command-line tool, which share their settings.
    case chatGPT
    case claudeCode
}

/// What TapCap gives an AI agent.
enum AIAppPart: CaseIterable {

    /// `tapcap mcp`, which the AI agent runs and uses TapCap through.
    case server

    /// Instructions for using the `tapcap` command.
    case skill

    /// The apps that can have it. Claude Desktop takes skills only by upload, so TapCap can't add one.
    var apps: [AIApp] {
        switch self {
        case .server:
            return AIApp.allCases

        case .skill:
            return [.chatGPT, .claudeCode]
        }
    }
}

/// Adds TapCap to AI agents, and takes it out again. TapCap never edits their settings itself:
/// - Codex and Claude Code have commands that add an MCP server.
/// - Claude Desktop installs extensions. TapCap opens one in it, and the person clicks Install there.
/// - A skill is a link in an app's skills folder to the copy inside this app, so updating TapCap updates the skill.
///
/// Not a singleton: it keeps no state.
final class AIAppManager {
    private static let name = "tapcap"

    private let home: URL
    private let app: URL

    private var helper: URL {
        return self.app.appending(path: "Contents/Helpers/tapcap")
    }

    /// The extension for Claude Desktop, as it is before `makeExtension` packs it (`claude-extension/` in the repository).
    private var extensionSource: URL {
        return self.app.appending(path: "Contents/Resources/ClaudeExtension")
    }

    private var claudeDesktop: URL? {
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop")
    }

    private var skill: URL {
        return self.app.appending(path: "Contents/Resources/Skills/tapcap")
    }

    /// The standard entry for an MCP server, for apps TapCap can't add itself to.
    var configuration: String {
        get throws {
            let entry: [String: Any] = ["command": self.helper.path, "args": ["mcp"]]
            let json = try JSONSerialization.data(withJSONObject: ["mcpServers": [Self.name: entry]],
                                                  options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            return String(decoding: json, as: UTF8.self)
        }
    }

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser, app: URL = Bundle.main.bundleURL) {
        self.home = home
        self.app = app
    }

    func isInstalled(app: AIApp) -> Bool {
        switch app {
        case .claudeDesktop:
            return self.claudeDesktop != nil

        case .chatGPT:
            return self.codex != nil

        case .claudeCode:
            return self.claude != nil
        }
    }

    /// Whether an app has this copy of TapCap's part. One that has another copy's doesn't: adding it again points it
    /// at this one.
    func has(part: AIAppPart, app: AIApp) async -> Bool {
        switch part {
        case .server:
            // Its extension finds TapCap by itself, so any copy's will do.
            if app == .claudeDesktop {
                return self.hasExtension
            }

            return await self.serverPath(app: app) == self.helper.path

        case .skill:
            guard let link = self.skillLink(app: app),
                  let destination = try? FileManager.default.destinationOfSymbolicLink(atPath: link.path) else {
                return false
            }

            return destination == self.skill.path
        }
    }

    /// The file or link that adding a part changes, or nil for Claude Desktop, which asks the person itself.
    func location(part: AIAppPart, app: AIApp) -> URL? {
        return part == .skill ? self.skillLink(app: app) : self.settingsFile(app: app)
    }

    func add(part: AIAppPart, app: AIApp) async throws {
        switch part {
        case .server:
            try await self.addServer(app: app)

        case .skill:
            try self.addSkill(app: app)
        }
    }

    func remove(part: AIAppPart, app: AIApp) async throws {
        switch part {
        case .server:
            try await self.removeServer(app: app)

        case .skill:
            // Only ever a link: has(part:app:) is false for anything else, and then there's nothing to remove.
            if await self.has(part: .skill, app: app), let link = self.skillLink(app: app) {
                try FileManager.default.removeItem(at: link)
            }
        }
    }

    // MARK: - Claude Desktop's extension
    /// Whether Claude Desktop has TapCap's extension. It keeps each one unpacked, in a folder of its own.
    private var hasExtension: Bool {
        let folder = self.home.appending(path: "Library/Application Support/Claude/Claude Extensions")
        let extensions = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []

        return extensions.contains { installed in
            let manifest = try? self.json(file: installed.appending(path: "manifest.json"))
            return manifest?["name"] as? String == Self.name
        }
    }

    /// Opens the extension in Claude Desktop, which shows what it is and asks whether to install it.
    private func openExtension() async throws {
        guard let claudeDesktop = self.claudeDesktop else {
            throw AIAppError.notInstalled
        }

        try await NSWorkspace.shared.open([try await self.makeExtension()], withApplicationAt: claudeDesktop,
                                          configuration: NSWorkspace.OpenConfiguration())
    }

    /// Packs the extension, with this copy's version and where it is. It has no server in it, only a script that runs
    /// the `tapcap` inside TapCap.app: a second one would be out of date after TapCap's next update.
    ///
    /// - Returns: the packed file, in the temporary folder. Claude Desktop reads it again when Install is clicked, so
    ///   it's left there, and replaced the next time.
    func makeExtension() async throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "TapCap Extension \(UUID().uuidString)")
        let packed = FileManager.default.temporaryDirectory.appending(path: "TapCap.mcpb")
        try FileManager.default.copyItem(at: self.extensionSource, to: folder)

        defer {
            try? FileManager.default.removeItem(at: folder)
        }

        let file = folder.appending(path: "manifest.json")
        var manifest = try self.json(file: file)
        manifest["version"] = Bundle(url: self.app)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? manifest["version"]
        try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]).write(to: file)
        try Data(self.app.path.utf8).write(to: folder.appending(path: "server/app-path"))

        // An .mcpb is a zip. ditto replaces one that's there.
        try await Shell.run(executable: "/usr/bin/ditto", arguments: ["-c", "-k", "--norsrc", "--noextattr", folder.path, packed.path])
        return packed
    }

    // MARK: - MCP server
    private func settingsFile(app: AIApp) -> URL? {
        switch app {
        case .claudeDesktop:
            return nil

        case .chatGPT:
            return self.home.appending(path: ".codex/config.toml")

        case .claudeCode:
            return self.home.appending(path: ".claude.json")
        }
    }

    /// The `tapcap` an app runs, or nil if it doesn't have TapCap.
    private func serverPath(app: AIApp) async -> String? {
        switch app {
        case .claudeDesktop:
            return nil

        case .claudeCode:
            guard let file = self.settingsFile(app: app) else {
                return nil
            }

            let servers = try? self.json(file: file)["mcpServers"] as? [String: Any]
            return (servers?[Self.name] as? [String: Any])?["command"] as? String

        case .chatGPT:
            guard let codex = self.codex,
                  let output = try? await self.run(executable: codex, arguments: ["mcp", "get", Self.name, "--json"]) else {
                return nil
            }

            return (try? JSONDecoder().decode(CodexServer.self, from: Data(output.utf8)))?.transport.command
        }
    }

    private func addServer(app: AIApp) async throws {
        try self.backUpSettings(app: app)

        switch app {
        case .claudeDesktop:
            try await self.openExtension()

        case .chatGPT:
            // Replaces an entry that's already there.
            try await self.run(executable: self.codex, arguments: ["mcp", "add", Self.name, "--", self.helper.path, "mcp"])

        case .claudeCode:
            // It refuses to replace one.
            if await self.serverPath(app: app) != nil {
                try await self.removeServer(app: app)
            }

            try await self.run(executable: self.claude,
                               arguments: ["mcp", "add", "--scope", "user", Self.name, "--", self.helper.path, "mcp"])
        }
    }

    private func removeServer(app: AIApp) async throws {
        try self.backUpSettings(app: app)

        switch app {
        case .claudeDesktop:
            // Only Claude Desktop can remove an extension, in its settings.
            break

        case .chatGPT:
            try await self.run(executable: self.codex, arguments: ["mcp", "remove", Self.name])

        case .claudeCode:
            try await self.run(executable: self.claude, arguments: ["mcp", "remove", "--scope", "user", Self.name])
        }
    }

    private func json(file: URL) throws -> [String: Any] {
        return try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] ?? [:]
    }

    /// Keeps a copy of a settings file beside it, as it was before TapCap's last change.
    private func backUpSettings(app: AIApp) throws {
        guard let file = self.settingsFile(app: app), FileManager.default.fileExists(atPath: file.path) else {
            return
        }

        let backup = file.appendingPathExtension("tapcap-backup")

        if FileManager.default.fileExists(atPath: backup.path) {
            try FileManager.default.removeItem(at: backup)
        }

        try FileManager.default.copyItem(at: file, to: backup)
    }

    // MARK: - Skill
    private func skillLink(app: AIApp) -> URL? {
        switch app {
        case .claudeDesktop:
            return nil

        case .chatGPT:
            return self.home.appending(path: ".agents/skills/tapcap")

        case .claudeCode:
            return self.home.appending(path: ".claude/skills/tapcap")
        }
    }

    private func addSkill(app: AIApp) throws {
        guard let link = self.skillLink(app: app) else {
            return
        }

        // Another copy's link is replaced; a folder someone put there isn't.
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) != nil {
            try FileManager.default.removeItem(at: link)
        } else if FileManager.default.fileExists(atPath: link.path) {
            throw AIAppError.skillBlocked(link.path)
        }

        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: self.skill)
    }

    // MARK: - Their commands
    /// Codex's command: the one inside the ChatGPT app, or one installed by itself.
    private var codex: String? {
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") {
            let bundled = app.appending(path: "Contents/Resources/codex-cli/bin/codex").path

            if FileManager.default.isExecutableFile(atPath: bundled) {
                return bundled
            }
        }

        return Shell.find(executable: "codex")
    }

    /// Claude Code's command. Its installer puts it in a folder that apps opened from the Finder don't have on their PATH.
    private var claude: String? {
        let usual = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".local/bin/claude").path
        return FileManager.default.isExecutableFile(atPath: usual) ? usual : Shell.find(executable: "claude")
    }

    /// Runs one of their commands on this home folder's settings.
    @discardableResult
    private func run(executable: String?, arguments: [String]) async throws -> String {
        guard let executable else {
            throw AIAppError.notInstalled
        }

        return try await Shell.run(executable: executable, arguments: arguments, variables: ["HOME": self.home.path])
    }
}

/// What `codex mcp get --json` prints, as far as TapCap needs it.
private struct CodexServer: Decodable {
    struct Transport: Decodable {
        var command: String?
    }

    var transport: Transport
}

enum AIAppError: Error, CustomStringConvertible {
    case skillBlocked(String)
    case notInstalled

    var description: String {
        switch self {
        case .skillBlocked(let path):
            return String(localized: .aiAppsErrorSkillBlocked(path: path))

        case .notInstalled:
            return String(localized: .aiAppsErrorNotInstalled)
        }
    }
}
