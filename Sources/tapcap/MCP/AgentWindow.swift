//
//  AgentWindow.swift
//  TapCap
//
//  Created on 12/23/26.
//

import TapCapCore
import Foundation

/// Shows what an AI agent records in TapCap's window, so the person can follow along. Only the MCP server does: the
/// commands never open a window. Nor does a `tapcap` that isn't in the app, or with it turned off in Settings.
enum AgentWindow {

    /// The app to show things in, or nil if there's none, or it's turned off.
    private static var app: URL? {
        return TapCapState.load().showsAgentTakes == false ? nil : TapCapVersion.app()
    }

    /// Shows a project's take in the app's Preview, in the style as it is now. The app is opened if it has to be, but
    /// stays behind (-g): the person is in the middle of asking the agent for changes.
    ///
    /// - Returns: whether there's a window to show it.
    static func preview(file: TapCapFile) async -> Bool {
        guard let app = self.app, (try? AgentPreview.ask(file: file.url)) != nil else {
            return false
        }

        _ = try? await Shell.run(executable: "/usr/bin/open", arguments: ["-g", "-a", app.path])
        return true
    }

    /// Has the app list the takes again, if it's open: it does when a file comes or goes in the folder it watches.
    static func takesChanged() {
        let file = AgentWork.folder.appending(path: "takes-changed")
        try? Data().write(to: file)
        try? FileManager.default.removeItem(at: file)
    }

    /// Does some work, with somewhere to write its events for the window, or nil if there's no window to show it.
    static func show<Value>(work: AgentWork, doing: (AgentWorkWriter?) async throws -> Value) async throws -> Value {
        guard let app = self.app else {
            return try await doing(nil)
        }

        let writer = AgentWorkWriter(work: work)

        defer {
            writer.end()
        }

        // TapCap comes to the front as a take starts. For a render it stays behind, as for a preview.
        let arguments = work.kind == .take ? ["-a", app.path] : ["-g", "-a", app.path]
        _ = try? await Shell.run(executable: "/usr/bin/open", arguments: arguments)

        do {
            return try await doing(writer)
        } catch {
            // The agent is told, and may try again, so this isn't an alert.
            writer.add(event: .warning(String(describing: error)))
            throw error
        }
    }
}
