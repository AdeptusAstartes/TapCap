//
//  AIAppManagerTests.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import Foundation
import Testing
@testable import TapCap

/// Adding TapCap to AI apps, in a home folder of the test's own. The tests for ChatGPT and Claude Code use those apps'
/// own commands, so they're skipped on a Mac without them.
final class AIAppManagerTests {
    private static let claudeSettings = """
        {
          "mcpServers": {
            "other": { "type": "stdio", "command": "/usr/bin/true", "args": ["serve"], "env": { "KEY": "value" } }
          },
          "numStartups": 7,
          "projects": { "/Users/someone/App": { "allowedTools": ["Read"] } }
        }
        """

    private static let codexSettings = """
        # A comment
        model = "some-model"

        [mcp_servers.other]
        command = "/usr/bin/true"
        args = ["serve"]

        [projects."/Users/someone/App"]
        trust_level = "trusted"

        """

    /// Of the apps TapCap adds itself to with their own commands, those on this Mac. Claude Code's is usually in the home
    /// folder, which for these tests is one of their own, so the real one's is added to where TapCap looks.
    private static let appsWithCommands: [AIApp] = {
        if let home = getpwuid(getuid()).map({ record in
            return String(cString: record.pointee.pw_dir)
        }) {
            setenv("PATH", (ProcessInfo.processInfo.environment["PATH"] ?? "") + ":\(home)/.local/bin", 1)
        }

        return [.chatGPT, .claudeCode].filter { app in
            return AIAppManager().isInstalled(app: app)
        }
    }()

    private let home = FileManager.default.temporaryDirectory.appending(path: "AIAppManagerTests-\(UUID().uuidString)")
    private let app = URL(fileURLWithPath: "/Applications/Tap Cap.app")
    private let manager: AIAppManager

    init() throws {
        self.manager = AIAppManager(home: self.home, app: self.app)
        try FileManager.default.createDirectory(at: self.home, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: self.home)
    }

    /// The extension has no server in it: its script runs the one in TapCap.app.
    @Test func claudeDesktopsExtensionRunsTapCap() async throws {
        let packed = try await AIAppManager(home: self.home).makeExtension()
        let folder = self.home.appending(path: "Library/Application Support/Claude/Claude Extensions/tapcap")
        #expect(await !self.manager.has(part: .server, app: .claudeDesktop))
        try await Shell.run(executable: "/usr/bin/ditto", arguments: ["-x", "-k", packed.path, folder.path])
        #expect(await self.manager.has(part: .server, app: .claudeDesktop))

        let help = try await Shell.run(executable: "/bin/sh", arguments: [folder.appending(path: "server/tapcap.sh").path, "mcp", "--help"])
        #expect(help.contains("tapcap mcp"))
    }

    @Test(arguments: AIAppManagerTests.appsWithCommands)
    func serverIsAddedReplacedAndRemoved(app: AIApp) async throws {
        // Codex wants its folder to exist.
        try FileManager.default.createDirectory(at: self.home.appending(path: ".codex"), withIntermediateDirectories: true)
        #expect(await !self.manager.has(part: .server, app: app))

        // Another copy of TapCap's, then this one's in its place.
        let other = AIAppManager(home: self.home, app: URL(fileURLWithPath: "/Volumes/TapCap/TapCap.app"))
        try await other.add(part: .server, app: app)
        #expect(await !self.manager.has(part: .server, app: app))
        try await self.manager.add(part: .server, app: app)
        #expect(await self.manager.has(part: .server, app: app))

        try await self.manager.remove(part: .server, app: app)
        #expect(await !self.manager.has(part: .server, app: app))
    }

    /// People have other servers and settings in the same file. Theirs stay as they were, and the backup is the file from
    /// just before TapCap's last change.
    @Test(arguments: AIAppManagerTests.appsWithCommands)
    func otherSettingsAreKept(app: AIApp) async throws {
        let file = try #require(self.manager.location(part: .server, app: app))
        try #require(file.path.hasPrefix(self.home.path))
        let backup = file.appendingPathExtension("tapcap-backup")
        try self.write(text: app == .chatGPT ? Self.codexSettings : Self.claudeSettings, to: file)
        let theirs = try self.settingsBesidesTapCap(file: file, app: app)

        // Added, replaced by this copy's, then removed.
        let other = AIAppManager(home: self.home, app: URL(fileURLWithPath: "/Volumes/TapCap/TapCap.app"))
        let changes: [(isAdded: Bool, change: () async throws -> Void)] = [
            (false, {
                try await other.add(part: .server, app: app)
            }),
            (true, {
                try await self.manager.add(part: .server, app: app)
            }),
            (false, {
                try await self.manager.remove(part: .server, app: app)
            })
        ]

        for (isAdded, change) in changes {
            let before = try Data(contentsOf: file)
            try await change()
            #expect(await self.manager.has(part: .server, app: app) == isAdded)
            #expect(try self.settingsBesidesTapCap(file: file, app: app) == theirs)
            #expect(try Data(contentsOf: backup) == before)
        }
    }

    @Test(arguments: AIAppPart.skill.apps)
    func skillIsALinkToTheAppsCopy(app: AIApp) async throws {
        let link = try #require(self.manager.location(part: .skill, app: app))
        try await self.manager.add(part: .skill, app: app)
        #expect(await self.manager.has(part: .skill, app: app))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path).hasPrefix(self.app.path))

        try await self.manager.remove(part: .skill, app: app)
        #expect(await !self.manager.has(part: .skill, app: app))

        // A folder someone made there is never touched.
        try self.write(text: "Mine", to: link.appending(path: "SKILL.md"))
        await #expect(throws: AIAppError.self) {
            try await self.manager.add(part: .skill, app: app)
        }
        try await self.manager.remove(part: .skill, app: app)
        #expect(try String(contentsOf: link.appending(path: "SKILL.md"), encoding: .utf8) == "Mine")
    }

    // MARK: - Helpers
    /// The settings that were in the file to begin with. Claude Code adds some of its own whenever it runs, so of its
    /// file only the ones in `claudeSettings` count. Codex keeps its file's text, comments included.
    private func settingsBesidesTapCap(file: URL, app: AIApp) throws -> NSObject {
        let text = try String(contentsOf: file, encoding: .utf8)

        if app == .chatGPT {
            return text.components(separatedBy: "\n\n").filter { section in
                return !section.hasPrefix("[mcp_servers.tapcap]")
            }.joined(separator: "\n\n") as NSString
        }

        let original = try #require(JSONSerialization.jsonObject(with: Data(Self.claudeSettings.utf8)) as? [String: Any])
        var settings = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        var servers = settings["mcpServers"] as? [String: Any]
        servers?["tapcap"] = nil
        settings["mcpServers"] = servers
        return settings.filter { key, _ in
            return original[key] != nil
        } as NSDictionary
    }

    private func write(text: String, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }
}
