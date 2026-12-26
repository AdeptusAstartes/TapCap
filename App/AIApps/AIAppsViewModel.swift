//
//  AIAppsViewModel.swift
//  TapCap
//
//  Created on 12/22/26.
//

import AppKit

/// Adding TapCap to AI agents: in the welcome sheet, and in Settings. Each has its own, so an error shows only where the
/// button was clicked.
@MainActor
@Observable
final class AIAppsViewModel {

    /// One part of TapCap in one app.
    struct Choice: Hashable {
        var part: AIAppPart
        var app: AIApp
    }

    /// The apps on this Mac.
    private(set) var installed: [AIApp] = []

    /// What's been added.
    private(set) var added: Set<Choice> = []
    private(set) var isChanging = false

    /// What was added last, to say how to start using it.
    private(set) var lastAdded: Choice?

    var errorMessage: String?

    /// Off while TapCap runs from its disk image: what's added would lead nowhere once that's ejected.
    let canAdd = Bundle.main.staysInPlace

    private let manager = AIAppManager()

    func apps(part: AIAppPart) -> [AIApp] {
        return part.apps.filter { app in
            return self.installed.contains(app)
        }
    }

    /// Where a choice would be written, as people write paths. Nil if the app asks about it itself.
    func location(choice: Choice) -> String? {
        guard let location = self.manager.location(part: choice.part, app: choice.app) else {
            return nil
        }

        return (location.path as NSString).abbreviatingWithTildeInPath
    }

    /// The welcome sheet or Settings opened: shows what's installed now, and nothing about what was added the last time.
    func load() async {
        self.lastAdded = nil
        await self.refresh()
    }

    /// Looks again at which apps there are and what they have: they can change it themselves.
    func refresh() async {
        self.installed = AIApp.allCases.filter { app in
            return self.manager.isInstalled(app: app)
        }
        var added: Set<Choice> = []

        for part in AIAppPart.allCases {
            for app in self.apps(part: part) where await self.manager.has(part: part, app: app) {
                added.insert(Choice(part: part, app: app))
            }
        }

        self.added = added
    }

    func add(choice: Choice) async {
        await self.change(choice: choice, isAdding: true)
    }

    func remove(choice: Choice) async {
        await self.change(choice: choice, isAdding: false)
    }

    /// For any other app that takes MCP servers.
    func copyConfiguration() {
        do {
            let configuration = try self.manager.configuration
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(configuration, forType: .string)
        } catch {
            self.errorMessage = String(describing: error)
        }
    }

    private func change(choice: Choice, isAdding: Bool) async {
        self.isChanging = true
        self.lastAdded = nil

        do {
            if isAdding {
                try await self.manager.add(part: choice.part, app: choice.app)
                self.lastAdded = choice
            } else {
                try await self.manager.remove(part: choice.part, app: choice.app)
            }
        } catch {
            self.errorMessage = String(describing: error)
        }

        await self.refresh()
        self.isChanging = false
    }
}
