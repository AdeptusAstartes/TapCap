//
//  AgentTests.swift
//  TapCap
//
//  Created on 12/23/26.
//

import TapCapCore
import Foundation
import Testing
@testable import TapCap

/// What the window shows of an AI agent's work. The tests leave the files `tapcap mcp` would, in the test home folder,
/// and no agent, device, or rendering is involved.
///
/// The app these tests run in watches the same folder, and could take a request first. So `showAgentWork` is called
/// right after each request is made, with nothing awaited in between.
@MainActor
@Suite(.serialized)
struct AgentTests {

    /// An agent's render opens its project and is followed to its end. While it goes on, another request changes nothing.
    @Test func anAgentsRenderIsFollowedToItsEnd() async throws {
        let app = AppViewModel()
        let (rendered, take) = try self.makeProject(app: app)
        let (other, _) = try self.makeProject(app: app)
        try #require(app.document.file?.url == other.url)

        let work = AgentWork(kind: .render, file: rendered.url, take: take.path)
        let writer = AgentWorkWriter(work: work)

        defer {
            writer.end()
        }

        await app.showAgentWork()
        #expect(app.document.file?.url == rendered.url)
        #expect(app.takes.playingID == take.path)
        #expect(app.recording.viewState == .rendering)

        writer.add(event: .progress(0.5))
        writer.add(event: .warning("A warning"))
        try await self.waitUntil {
            return app.recording.progress == 0.5 && app.recording.warnings == ["A warning"]
        }

        try AgentPreview.ask(file: other.url)
        await app.showAgentWork()
        #expect(app.document.file?.url == rendered.url)
        #expect(app.recording.viewState == .rendering)

        writer.end()
        try await self.waitUntil {
            return app.recording.viewState == .idle
        }
    }

    /// An agent's change of style shows in the Preview, on the project's newest take, and renders nothing.
    @Test func anAgentsStyleChangeShowsInThePreview() async throws {
        let app = AppViewModel()
        let (changed, take) = try self.makeProject(app: app)
        _ = try self.makeProject(app: app)

        // The project isn't open at first, and then it is.
        for color in ["#FF9500", "#34C759"] {
            app.centerLayout.show(mode: .rendered)
            var file = try TapCapFile.load(url: changed.url)
            file.settings.style.color = color
            try file.save()

            try AgentPreview.ask(file: changed.url)
            await app.showAgentWork()
            #expect(app.document.file?.url == changed.url)
            #expect(app.styleEditor.style.color == color)
            #expect(app.takes.playingID == take.path)
            #expect(app.centerLayout.mode == .preview)
            #expect(app.recording.viewState == .idle)
        }
    }

    // MARK: - Helpers
    /// Sets up a project of one flow with two takes, and leaves it open. Returns its file and its newest take.
    private func makeProject(app: AppViewModel) throws -> (file: TapCapFile, take: URL) {
        let project = try TestProject()
        let flow = try project.addFlow(path: "journey.yaml")
        app.document.open(url: project.url)
        try #require(app.document.projectSettings).save()
        let file = try #require(app.document.file)
        try project.makeTake(file: file, flow: flow, name: "2026-12-17 10.00.00")
        return (file, try project.makeTake(file: file, flow: flow, name: "2026-12-17 11.00.00"))
    }

    private func waitUntil(condition: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(10)

        while !condition() && clock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }

        try #require(condition(), "It didn't happen in 10 seconds")
    }
}
