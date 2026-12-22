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

    @Test(arguments: [AIApp.chatGPT, .claudeCode].filter { app in
        return AIAppManager().isInstalled(app: app)
    })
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
    private func write(text: String, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }
}
