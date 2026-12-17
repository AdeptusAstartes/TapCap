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

        // A folder or project is open, but none of its flows or UI tests is picked yet.
        case choosingFlow(workspace: String)

        // A flow's or UI test's Adept file is open.
        case open(name: String)

        // The file couldn't be opened or saved.
        case failed(message: String)
    }

    private(set) var viewState: ViewState = .none
    private(set) var file: AdeptFile?

    /// The Maestro workspace open, if a folder was opened (nil for a single flow).
    private(set) var workspace: MaestroWorkspace?

    /// The UI tests in the open folder, or in the Xcode project opened.
    let uiTests = UITestsViewModel()

    /// Whether the Open panel is showing.
    var isChoosingFile = false

    /// Whether that panel is for a project (a folder of flows or an Xcode project) rather than
    /// a single flow or Adept file.
    private(set) var isChoosingProject = false

    /// Whether the sheet asking for a new manual recording's name is showing.
    var isNamingManualRecording = false

    /// What was opened recently that still exists, newest first.
    private(set) var recentPlaces: [URL] = []

    /// Called after a file is opened or closed (not after saves), so the takes list can follow.
    @ObservationIgnored var fileOpened: (() -> Void)?

    private let editor: StyleEditorViewModel

    @ObservationIgnored private var saveTask: Task<Void, Never>?

    // The file's modification date as of the last read or write, to notice edits made elsewhere.
    @ObservationIgnored private var knownDate: Date?

    init(editor: StyleEditorViewModel) {
        self.editor = editor
        self.loadRecentPlaces()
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
        guard let file = self.file, file.settings.runner == .maestro else {
            return nil
        }

        return file.flowURL
    }

    /// Whether a UI test is the one open.
    func isOpen(test: String, project: URL) -> Bool {
        guard let file = self.file, file.settings.runner == .xcuitest else {
            return false
        }

        return file.settings.test == test && file.projectURL == project.standardizedFileURL
    }

    /// Reopens what the app had open last: its folder or project and flow or UI test, or the
    /// last one used.
    func openLast() {
        let state = AdeptState.load()

        if let workspace = state.lastWorkspace, FileManager.default.fileExists(atPath: workspace) {
            self.open(url: URL(fileURLWithPath: workspace))

            // The last flow or UI test, if it belongs to what's open.
            if let last = state.lastFile, let file = try? AdeptFile.load(url: URL(fileURLWithPath: last)), self.contains(file: file) {
                self.openFile(url: file.url)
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
            self.uiTests.load(folder: nil)
            self.viewState = .none
        }
    }

    /// Shows the Open panel for a single flow or Adept file (File ▸ Open File…).
    func chooseFile() {
        self.isChoosingProject = false
        self.isChoosingFile = true
    }

    /// Shows the Open panel for a project: the folder with the Maestro flows, or the Xcode project
    /// with the UI tests (File ▸ Open Project…).
    func chooseProject() {
        self.isChoosingProject = true
        self.isChoosingFile = true
    }

    func open(url: URL) {
        var isFolder: ObjCBool = false
        AdeptState.remember(recent: url)
        self.loadRecentPlaces()

        if AdeptFile.isXcodeProject(url: url) {
            self.openProject(url: url)
            return
        }

        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) && isFolder.boolValue {
            self.openWorkspace(folder: url)
            return
        }

        self.workspace = nil
        self.uiTests.load(folder: nil)
        AdeptState.remember(workspace: nil)
        self.openFile(url: url)
    }

    /// Opens a UI test's Adept file: the one beside the project named after the test, made with
    /// the default settings if it's missing.
    func open(test: String, project: URL, scheme: String) {
        self.saveNow()

        do {
            let url = AdeptFile.url(forTest: test, project: project)
            var file: AdeptFile

            if FileManager.default.fileExists(atPath: url.path) {
                file = try AdeptFile.load(url: url)
            } else {
                file = AdeptFile.makeNew(project: project, scheme: scheme, test: test)
                try file.save()
            }

            try file.runner.checkTarget()
            self.show(file: file)
            AdeptState.remember(file: file.url)
            self.fileOpened?()
        } catch {
            self.file = nil
            self.viewState = .failed(message: String(describing: error))
            self.fileOpened?()
        }
    }

    /// Opens an Xcode project or workspace by itself, to pick one of its UI tests.
    private func openProject(url: URL) {
        self.saveNow()
        self.workspace = nil
        self.file = nil
        self.uiTests.load(project: url)
        AdeptState.remember(workspace: url)
        self.viewState = .choosingFlow(workspace: url.lastPathComponent)
        self.fileOpened?()
    }

    /// Whether a file's flow or UI test is in what's open.
    private func contains(file: AdeptFile) -> Bool {
        switch file.settings.runner {
        case .maestro:
            return self.workspace?.flows.contains(file.flowURL) == true

        case .xcuitest:
            return self.uiTests.projects.contains { project in
                return project.url == file.projectURL
            }

        case .manual:
            return false
        }
    }

    /// Asks for a name for a new recording made by hand (File ▸ New Manual Recording…).
    func newManualRecording() {
        self.isNamingManualRecording = true
    }

    /// Creates a recording made by hand, `~/Movies/Adept/<name>/<name>.adept.json` with its takes
    /// beside it, and opens it. One that already exists under that name is opened as it is.
    func createManualRecording(name: String) {
        self.isNamingManualRecording = false
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "-")

        guard !trimmed.isEmpty else {
            return
        }

        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/Adept").appendingPathComponent(trimmed)
        let file = AdeptFile.makeManual(name: trimmed, folder: folder)

        do {
            if !FileManager.default.fileExists(atPath: file.url.path) {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try file.save()
            }

            self.open(url: file.url)
        } catch {
            self.viewState = .failed(message: "Couldn't create \(file.url.path): \(error.localizedDescription)")
        }
    }

    /// Whether something is open to close.
    var canClose: Bool {
        return self.viewState != .none
    }

    /// Closes what's open (File ▸ Close Project): back to the start screen, its tests no longer
    /// watched, and nothing reopened at the next launch.
    func close() {
        self.saveNow()
        self.file = nil
        self.workspace = nil
        self.uiTests.load(folder: nil)
        AdeptState.forget()
        self.viewState = .none
        self.fileOpened?()
    }

    func clearRecentPlaces() {
        AdeptState.clearRecentPlaces()
        self.loadRecentPlaces()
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
        self.uiTests.load(folder: folder)
        AdeptState.remember(workspace: workspace.folder)

        if workspace.flows.isEmpty && self.uiTests.projects.isEmpty {
            self.viewState = .failed(message: "\(workspace.name) has no Maestro flows (no .yaml files at its top level other than config.yaml, or matching the flows: list in its config.yaml) and no Xcode projects.")
        } else {
            self.viewState = .choosingFlow(workspace: workspace.name)
        }

        self.fileOpened?()

        // With only one flow and no UI tests, there's nothing to choose.
        if workspace.flows.count == 1 && self.uiTests.projects.isEmpty, let only = workspace.flows.first {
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

            try file.runner.checkTarget()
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

    private func loadRecentPlaces() {
        self.recentPlaces = (AdeptState.load().recentPlaces ?? []).map { path in
            return URL(fileURLWithPath: path)
        }.filter { url in
            return FileManager.default.fileExists(atPath: url.path)
        }
    }

    private func modificationDate(of url: URL) -> Date? {
        return (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }
}
