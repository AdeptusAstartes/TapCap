//
//  FlowListTests.swift
//  TapCap
//
//  Created on 12/23/26.
//

import TapCapCore
import Foundation
import Testing
@testable import TapCap

/// The list of flows follows the project's folder while the project is open: people write flows in another app.
@MainActor
@Suite(.serialized)
struct FlowListTests {

    @Test func addingRenamingAndDeletingFlowsUpdatesTheList() async throws {
        let project = try TestProject()
        try project.addFlow(path: "checkout.yaml")
        let login = try project.addFlow(path: "login.yaml")
        let document = self.makeDocument()
        document.open(url: project.url)
        try #require(document.projectSettings).save()
        #expect(self.flows(document: document) == ["checkout.yaml", "login.yaml"])

        let search = try project.addFlow(path: "search.yaml")
        try await self.waitForFlows(expected: ["checkout.yaml", "login.yaml", "search.yaml"], document: document)

        try FileManager.default.moveItem(at: search, to: project.url.appendingPathComponent("find.yaml"))
        try await self.waitForFlows(expected: ["checkout.yaml", "find.yaml", "login.yaml"], document: document)

        try FileManager.default.removeItem(at: login)
        try await self.waitForFlows(expected: ["checkout.yaml", "find.yaml"], document: document)
    }

    /// `config.yaml` says which flows Maestro runs, so changing it changes the list with no flow added.
    @Test func changingTheConfigUpdatesTheList() async throws {
        let project = try TestProject()
        try project.addFlow(path: "login.yaml")
        try project.addFlow(path: "onboarding/welcome.yaml")
        let document = self.makeDocument()
        document.open(url: project.url)
        try #require(document.projectSettings).save()
        #expect(self.flows(document: document) == ["login.yaml"])

        try project.write(path: "config.yaml", text: "flows:\n  - \"onboarding/*\"\n")
        try await self.waitForFlows(expected: ["onboarding/welcome.yaml"], document: document)
    }

    @Test func aFlowAddedDuringSetupIsListed() async throws {
        let project = try TestProject()
        try project.addFlow(path: "checkout.yaml")
        try project.addFlow(path: "login.yaml")
        let document = self.makeDocument()
        document.open(url: project.url)
        let sheet = try #require(document.projectSettings)

        try project.addFlow(path: "search.yaml")
        sheet.save()
        try await self.waitForFlows(expected: ["checkout.yaml", "login.yaml", "search.yaml"], document: document)
    }

    // MARK: - Helpers
    private func makeDocument() -> DocumentViewModel {
        return DocumentViewModel(editor: StyleEditorViewModel())
    }

    /// The flows Maestro would run, as the left panel lists them.
    private func flows(document: DocumentViewModel) -> [String] {
        return document.workspaces.flatMap { workspace in
            return workspace.flows.map { flow in
                return workspace.relativePath(of: flow)
            }
        }
    }

    /// Changes are gathered for a second before the list follows. A busy Mac (GitHub's) can take longer.
    private func waitForFlows(expected: [String], document: DocumentViewModel) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(15)

        while self.flows(document: document) != expected && clock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }

        #expect(self.flows(document: document) == expected)
    }
}
