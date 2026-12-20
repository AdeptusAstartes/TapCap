//
//  MaestroWorkspaceTests.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation
import Testing
@testable import TapCapCore

struct MaestroWorkspaceTests {

    private static let flow = "appId: com.example.app\n---\n- launchApp\n"

    /// A workspace folder with these files (paths relative to it).
    private func makeWorkspace(files: [String: String]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-workspace-\(UUID().uuidString)")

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
            "login.yaml": Self.flow,
            "checkout.yml": Self.flow,
            "notes.txt": "",
            "helpers/scroll.yaml": Self.flow,
            "demo.tapcap.json": "{}"
        ])

        let workspace = MaestroWorkspace.load(folder: folder)
        #expect(self.names(workspace: workspace) == ["checkout.yml", "login.yaml"])

        // The others are listed too, by folder.
        #expect(workspace.subfolders.map(\.name) == ["helpers"])
        #expect(workspace.allFlows.count == 3)
    }

    @Test func onlyFilesWithAnAppOrURLAreFlows() throws {
        let files = [
            "plain.yaml": ("appId: com.example.app\n---\n- launchApp", true),
            "website.yaml": ("url: https://example.com\n---\n- launchApp", true),
            "after-comments.yaml": ("# Needs a login\n\nname: Login\ntags:\n  - smoke\nappId: com.example.app\n---\n- launchApp", true),
            "opens-with-dashes.yaml": ("---\nappId: com.example.app\n---\n- launchApp", true),
            "quoted.yaml": ("\"appId\": com.example.app\n---\n- launchApp", true),
            "variable.yaml": ("appId: ${APP_ID}\n---\n- launchApp", true),

            // Still a flow, so that running it says what's wrong.
            "mistake.yaml": ("appId: com.example.app\n---\n- launchAp: [", true),

            "docker-compose.yml": ("services:\n  web:\n    image: nginx\n    url: https://example.com", false),
            "in-the-steps.yaml": ("name: Login\n---\n- launchApp\nappId: com.example.app", false),
            "commented-out.yaml": ("# appId: com.example.app\nname: Login\n---\n- launchApp", false),
            "empty.yaml": ("", false),
            "notes.txt": ("appId: com.example.app\n---\n", false)
        ]
        let folder = try self.makeWorkspace(files: files.mapValues(\.0))

        for (name, (_, isFlow)) in files {
            #expect(MaestroWorkspace.isFlow(file: folder.appendingPathComponent(name)) == isFlow, "\(name)")
        }
    }

    // MARK: - Finding workspaces
    @Test func flowsAreFoundOneFolderDown() throws {
        let folder = try self.makeWorkspace(files: [
            "README.md": "",
            "docker-compose.yml": "services:\n",
            "maestro/login.yaml": Self.flow,
            "maestro/subflows/scroll.yaml": Self.flow,
            ".maestro/hidden.yaml": Self.flow,
            "app/deep/too-deep.yaml": Self.flow,
            "node_modules/package.yaml": Self.flow
        ])
        let workspaces = MaestroWorkspace.find(in: folder)

        #expect(workspaces.map(\.name) == [".maestro", "maestro"])
        #expect(workspaces.last?.subfolders.map(\.name) == ["subflows"])
    }

    // Its subfolders belong to it then, rather than being workspaces of their own.
    @Test func aFolderWithFlowsIsTheWorkspace() throws {
        let folder = try self.makeWorkspace(files: ["login.yaml": Self.flow, "subflows/scroll.yaml": Self.flow])
        let workspaces = MaestroWorkspace.find(in: folder)

        #expect(workspaces.map(\.folder.path) == [folder.standardizedFileURL.path])
        #expect(workspaces.first?.subfolders.first?.flows.count == 1)
    }

    @Test func configIsNeverAFlow() throws {
        let folder = try self.makeWorkspace(files: [
            "config.yaml": "flows:\n  - \"*\"\n",
            "preview.yaml": Self.flow
        ])

        #expect(self.names(workspace: MaestroWorkspace.load(folder: folder)) == ["preview.yaml"])
        #expect(MaestroWorkspace.isConfig(url: folder.appendingPathComponent("config.yaml")))
    }

    @Test func flowPatternsReachIntoSubfolders() throws {
        let folder = try self.makeWorkspace(files: [
            "config.yaml": "# Comment\nflows:\n  - \"onboarding/*\"\n  - top.yaml # just this one\nappId: com.example.app\n",
            "top.yaml": Self.flow,
            "other.yaml": Self.flow,
            "onboarding/welcome.yaml": Self.flow,
            "onboarding/deeper/skip.yaml": Self.flow
        ])

        #expect(self.names(workspace: MaestroWorkspace.load(folder: folder)) == ["onboarding/welcome.yaml", "top.yaml"])
    }

    @Test func inlinePatternsAndDoubleStar() throws {
        let folder = try self.makeWorkspace(files: [
            "config.yaml": "flows: [\"**\"]\n",
            "a.yaml": Self.flow,
            "x/y/b.yaml": Self.flow
        ])

        #expect(self.names(workspace: MaestroWorkspace.load(folder: folder)) == ["a.yaml", "x/y/b.yaml"])
    }

    @Test func configAsAFlowIsRefused() throws {
        let folder = try self.makeWorkspace(files: [
            "config.yaml": "flows:\n  - \"*\"\n",
            "config.tapcap.json": "{\"tapcap\": 1, \"flow\": \"config.yaml\"}"
        ])
        let file = try TapCapFile.load(url: folder.appendingPathComponent("config.tapcap.json"))

        #expect(throws: TapCapFileError.self) {
            try file.checkFlow()
        }
    }
}
