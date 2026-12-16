//
//  MaestroWorkspaceTests.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation
import Testing
@testable import AdeptCore

struct MaestroWorkspaceTests {

    /// A workspace folder with these files (paths relative to it).
    private func makeWorkspace(files: [String: String]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("adept-workspace-\(UUID().uuidString)")

        for (path, text) in files {
            let url = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
        }

        return folder
    }

    private func names(workspace: MaestroWorkspace) -> [String] {
        return workspace.flows.map { flow in
            return String(flow.path.dropFirst(workspace.folder.path.count + 1))
        }
    }

    @Test func withoutConfigOnlyTopLevelFlowsCount() throws {
        let folder = try self.makeWorkspace(files: [
            "login.yaml": "",
            "checkout.yml": "",
            "notes.txt": "",
            "helpers/scroll.yaml": "",
            "demo.adept.json": "{}"
        ])

        #expect(self.names(workspace: MaestroWorkspace.load(folder: folder)) == ["checkout.yml", "login.yaml"])
    }

    @Test func configIsNeverAFlow() throws {
        let folder = try self.makeWorkspace(files: [
            "config.yaml": "flows:\n  - \"*\"\n",
            "preview.yaml": ""
        ])

        #expect(self.names(workspace: MaestroWorkspace.load(folder: folder)) == ["preview.yaml"])
        #expect(MaestroWorkspace.isConfig(url: folder.appendingPathComponent("config.yaml")))
    }

    @Test func flowPatternsReachIntoSubfolders() throws {
        let folder = try self.makeWorkspace(files: [
            "config.yaml": "# Comment\nflows:\n  - \"onboarding/*\"\n  - top.yaml # just this one\nappId: com.example.app\n",
            "top.yaml": "",
            "other.yaml": "",
            "onboarding/welcome.yaml": "",
            "onboarding/deeper/skip.yaml": ""
        ])

        #expect(self.names(workspace: MaestroWorkspace.load(folder: folder)) == ["onboarding/welcome.yaml", "top.yaml"])
    }

    @Test func inlinePatternsAndDoubleStar() throws {
        let folder = try self.makeWorkspace(files: [
            "config.yaml": "flows: [\"**\"]\n",
            "a.yaml": "",
            "x/y/b.yaml": ""
        ])

        #expect(self.names(workspace: MaestroWorkspace.load(folder: folder)) == ["a.yaml", "x/y/b.yaml"])
    }

    @Test func configAsAFlowIsRefused() throws {
        let folder = try self.makeWorkspace(files: [
            "config.yaml": "flows:\n  - \"*\"\n",
            "config.adept.json": "{\"adept\": 1, \"flow\": \"config.yaml\"}"
        ])
        let file = try AdeptFile.load(url: folder.appendingPathComponent("config.adept.json"))

        #expect(throws: AdeptFileError.self) {
            try file.checkFlow()
        }
    }
}
