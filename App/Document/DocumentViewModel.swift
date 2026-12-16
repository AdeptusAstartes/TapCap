//
//  DocumentViewModel.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import Foundation

/// The open Adept file. The style editor edits its style, and every change is saved to the file
/// (in full, like every Adept file), so the CLI sees the same settings.
@MainActor
@Observable
final class DocumentViewModel {

    enum ViewState: Equatable {

        // Nothing open yet.
        case none

        // A workspace is open, but none of its flows is picked yet.
        case choosingFlow(workspace: String)

        // A flow's Adept file is open.
        case open(name: String)

        // The file couldn't be opened or saved.
        case failed(message: String)
    }

    private(set) var viewState: ViewState = .none
    private(set) var file: AdeptFile?

    /// The Maestro workspace open, if a folder was opened (nil for a single flow).
    private(set) var workspace: MaestroWorkspace?

    /// Whether the Open panel is showing.
    var isChoosingFile = false

    /// Called after a file is opened or closed (not after saves), so the takes list can follow.
    @ObservationIgnored var fileOpened: (() -> Void)?

    private let editor: StyleEditorViewModel

    @ObservationIgnored private var saveTask: Task<Void, Never>?

    // The file's modification date as of the last read or write, to notice edits made elsewhere.
    @ObservationIgnored private var knownDate: Date?

    init(editor: StyleEditorViewModel) {
        self.editor = editor
        editor.styleChanged = { [weak self] in
            self?.scheduleSave()
        }
    }

    var title: String {
        switch self.viewState {
        case .none:
            return "Adept"

        case .choosingFlow(let workspace):
            return workspace

        case .open(let name):
            return name

        case .failed:
            return "Adept"
        }
    }

    /// The open flow's file, for showing which flow is selected.
    var flowURL: URL? {
        return self.file?.flowURL
    }

    /// Reopens what the app had open last: its workspace and flow, or the last flow used.
    func openLast() {
        let state = AdeptState.load()

        if let workspace = state.lastWorkspace, FileManager.default.fileExists(atPath: workspace) {
            self.openWorkspace(folder: URL(fileURLWithPath: workspace))

            // The last flow, if it belongs to this workspace.
            if let last = state.lastFile, let file = try? AdeptFile.load(url: URL(fileURLWithPath: last)),
               self.workspace?.flows.contains(file.flowURL) == true {
                self.open(flow: file.flowURL)
            }

            return
        }

        if let last = state.lastFile {
            self.open(url: URL(fileURLWithPath: last))
        }

        // What was open last time can't be opened now (moved, deleted, or never valid): start
        // fresh rather than greeting the person with an error they didn't just cause.
        if case .failed = self.viewState {
            self.workspace = nil
            self.viewState = .none
        }
    }

    /// Opens what the person picked: a Maestro workspace folder, a flow, or an Adept file.
    /// Shows the Open panel (File ▸ Open…).
    func chooseFile() {
        self.isChoosingFile = true
    }

    func open(url: URL) {
        var isFolder: ObjCBool = false

        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && isFolder.boolValue {
            self.openWorkspace(folder: url)
            return
        }

        self.workspace = nil
        AdeptState.remember(workspace: nil)
        self.openFile(url: url)
    }

    /// Opens one of the workspace's flows.
    func open(flow: URL) {
        self.openFile(url: flow)
    }

    private func openWorkspace(folder: URL) {
        self.saveNow()

        let workspace = MaestroWorkspace.load(folder: folder)
        self.workspace = workspace
        self.file = nil
        AdeptState.remember(workspace: workspace.folder)

        if workspace.flows.isEmpty {
            self.viewState = .failed(message: "\(workspace.name) has no Maestro flows: no .yaml files at its top level (other than config.yaml), or matching the flows: list in its config.yaml.")
        } else {
            self.viewState = .choosingFlow(workspace: workspace.name)
        }

        self.fileOpened?()

        // With only one flow, there's nothing to choose.
        if workspace.flows.count == 1, let only = workspace.flows.first {
            self.openFile(url: only)
        }
    }

    /// Opens an Adept file, or a flow's Adept file (made with the default settings if missing).
    private func openFile(url: URL) {
        self.saveNow()

        do {
            var file: AdeptFile

            if MaestroWorkspace.isConfig(url: url) {
                throw AdeptFileError.workspaceConfig(url)
            } else if AdeptFile.isFlow(url: url) {
                let adeptURL = AdeptFile.url(forFlow: url)

                if FileManager.default.fileExists(atPath: adeptURL.path) {
                    file = try AdeptFile.load(url: adeptURL)
                } else {
                    file = AdeptFile.makeNew(flow: url)
                    try file.save()
                }
            } else if AdeptFile.isAdeptFile(url: url) {
                file = try AdeptFile.load(url: url)
            } else {
                throw AdeptFileError.notAFlow(url)
            }

            try file.checkFlow()
            self.show(file: file)
            AdeptState.remember(file: file.url)
            self.fileOpened?()
        } catch {
            self.file = nil
            self.viewState = .failed(message: String(describing: error))
            self.fileOpened?()
        }
    }

    /// Replaces the style with another (a take's, say). It's an edit like any other, so it's saved.
    func use(style: TouchStyle) {
        self.editor.style = style
    }

    /// Writes any pending change now (before a take or an export, which read the file).
    func saveNow() {
        guard self.saveTask != nil else {
            return
        }

        self.saveTask?.cancel()
        self.saveTask = nil
        self.save()
    }

    /// Picks up edits made to the file outside the app (in an editor, or by `adept edit`).
    func reloadIfChanged() {
        guard let file = self.file, self.saveTask == nil, self.modificationDate(of: file.url) != self.knownDate else {
            return
        }

        do {
            self.show(file: try AdeptFile.load(url: file.url))
        } catch {
            self.viewState = .failed(message: String(describing: error))
        }
    }

    private func show(file: AdeptFile) {
        self.file = file
        self.knownDate = self.modificationDate(of: file.url)
        self.editor.load(style: file.settings.style)
        self.viewState = .open(name: file.name)
    }

    /// Saves shortly after the last change, so dragging a slider doesn't write the file 60 times
    /// a second.
    private func scheduleSave() {
        guard self.file != nil else {
            return
        }

        self.saveTask?.cancel()
        self.saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))

            guard !Task.isCancelled, let self else {
                return
            }

            self.saveTask = nil
            self.save()
        }
    }

    private func save() {
        guard var file = self.file else {
            return
        }

        file.settings.style = self.editor.style

        do {
            try file.save()
            self.file = file
            self.knownDate = self.modificationDate(of: file.url)
        } catch {
            self.viewState = .failed(message: "Couldn't save \(file.url.path): \(error.localizedDescription)")
        }
    }

    private func modificationDate(of url: URL) -> Date? {
        return (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }
}
