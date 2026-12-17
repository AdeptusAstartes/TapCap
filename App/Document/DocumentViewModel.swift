//
//  DocumentViewModel.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import Foundation
import UniformTypeIdentifiers

/// What's open: a folder of flows and projects, an Xcode project or a single file, and the Adept file
/// of the flow or test picked in it. The style editor edits its style, and every change is saved to the file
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

    /// The Android tests in the open folder.
    let androidTests = AndroidTestsViewModel()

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
    private let documentManager = DocumentManager()

    @ObservationIgnored private var saveTask: Task<Void, Never>?

    // The file's modification date as of the last read or write, to notice edits made elsewhere.
    @ObservationIgnored private var knownDate: Date?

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

    /// What the Open panel offers: for a project, a folder of flows or an Xcode project or workspace
    /// (packages: folders that open as one file); otherwise also single flows and Adept files.
    var openableTypes: [UTType] {
        let extensions = self.isChoosingProject ? ["xcodeproj", "xcworkspace"] : ["xcodeproj", "xcworkspace", "json", "yaml", "yml"]

        return [.folder] + extensions.compactMap { fileExtension in
            return UTType(filenameExtension: fileExtension)
        }
    }

    /// Whether something is open to close.
    var canClose: Bool {
        return self.viewState != .none
    }

    init(editor: StyleEditorViewModel) {
        self.editor = editor
        self.loadRecentPlaces()
        editor.styleChanged = { [weak self] in
            self?.scheduleSave()
        }
    }

    /// Whether a UI test is the one open.
    func isOpen(test: String, project: URL) -> Bool {
        guard let file = self.file, file.settings.runner == .xcuitest else {
            return false
        }

        return file.settings.test == test && file.projectURL == project.standardizedFileURL
    }

    /// Whether an Android test is the one open.
    func isOpen(androidTest test: String, module: String, project: URL) -> Bool {
        guard let file = self.file, file.settings.runner == .instrumented else {
            return false
        }

        return file.settings.test == test && file.settings.module == module && file.projectURL.path == project.standardizedFileURL.path
    }

    /// Reopens what the app had open last: its folder or project and flow or UI test, or the
    /// last one used.
    func openLast() {
        let last = self.documentManager.lastSession()

        if let place = last.place {
            self.open(url: place)

            // The last flow or UI test, if it belongs to what's open.
            if let url = last.file, let file = try? AdeptFile.load(url: url), self.contains(file: file) {
                self.openFile(url: url)
            }

            return
        }

        if let file = last.file {
            self.open(url: file)
        }

        // What was open last time can't be opened now (moved, deleted, or never valid): start
        // fresh rather than greeting the person with an error they didn't just cause.
        if case .failed = self.viewState {
            self.workspace = nil
            self.loadTests(folder: nil)
            self.viewState = .none
        }
    }

    /// Shows the Open panel for a single flow or Adept file (File ▸ Open File…).
    func chooseFile() {
        self.isChoosingProject = false
        self.isChoosingFile = true
    }

    /// Shows the Open panel for a project: the folder with the Maestro flows or the Android project, or
    /// the Xcode project with the UI tests (File ▸ Open Project…).
    func chooseProject() {
        self.isChoosingProject = true
        self.isChoosingFile = true
    }

    /// Opens anything Adept can: a folder, an Xcode project, a flow or an Adept file.
    func open(url: URL) {
        self.documentManager.remember(recent: url)
        self.loadRecentPlaces()

        switch self.documentManager.kind(of: url) {
        case .project:
            self.openProject(url: url)

        case .folder:
            self.openWorkspace(folder: url)

        case .file:
            self.workspace = nil
            self.loadTests(folder: nil)
            self.documentManager.remember(place: nil)
            self.openFile(url: url)
        }
    }

    /// Opens one of the workspace's flows.
    func open(flow: URL) {
        self.openFile(url: flow)
    }

    /// Opens one of a project's UI tests.
    func open(test: String, project: URL, scheme: String) {
        self.openFile {
            return try self.documentManager.file(test: test, project: project, scheme: scheme)
        }
    }

    /// Opens one of a project's Android tests.
    func open(androidTest test: String, module: String, variant: String, project: URL) {
        self.openFile {
            return try self.documentManager.file(androidTest: test, module: module, variant: variant, project: project)
        }
    }

    /// Finds the UI tests and Android tests in a folder (nil: none is open).
    private func loadTests(folder: URL?) {
        self.uiTests.load(folder: folder)
        self.androidTests.load(folder: folder)
    }

    /// Opens an Xcode project or workspace by itself, to pick one of its UI tests.
    private func openProject(url: URL) {
        self.saveNow()
        self.workspace = nil
        self.file = nil
        self.androidTests.load(folder: nil)
        self.uiTests.load(project: url)
        self.documentManager.remember(place: url)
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

        case .instrumented:
            return self.androidTests.projects.contains { project in
                return project.url.path == file.projectURL.path
            }

        case .manual:
            return false
        }
    }

    /// Asks for a name for a new recording made by hand (File ▸ New Manual Recording…).
    func newManualRecording() {
        self.isNamingManualRecording = true
    }

    /// Creates a recording made by hand and opens it. One that already exists under that name is
    /// opened as it is.
    func createManualRecording(name: String) {
        self.isNamingManualRecording = false
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            return
        }

        do {
            self.open(url: try self.documentManager.manualRecording(name: trimmed))
        } catch {
            self.viewState = .failed(message: String(describing: error))
        }
    }

    /// Closes what's open (File ▸ Close Project): back to the start screen, its tests no longer
    /// watched, and nothing reopened at the next launch.
    func close() {
        self.saveNow()
        self.file = nil
        self.workspace = nil
        self.loadTests(folder: nil)
        self.documentManager.forgetSession()
        self.viewState = .none
        self.fileOpened?()
    }

    func clearRecentPlaces() {
        self.documentManager.clearRecentPlaces()
        self.loadRecentPlaces()
    }

    private func openWorkspace(folder: URL) {
        self.saveNow()

        let workspace = MaestroWorkspace.load(folder: folder)
        self.workspace = workspace
        self.file = nil
        self.loadTests(folder: folder)
        self.documentManager.remember(place: workspace.folder)

        let hasTests = !self.uiTests.projects.isEmpty || !self.androidTests.projects.isEmpty

        if workspace.flows.isEmpty && !hasTests {
            self.viewState = .failed(message: "\(workspace.name) has no Maestro flows (no .yaml files at its top level other than config.yaml, or matching the flows: list in its config.yaml), no Xcode projects and no Android projects.")
        } else {
            self.viewState = .choosingFlow(workspace: workspace.name)
        }

        self.fileOpened?()

        // With only one flow and no tests, there's nothing to choose.
        if workspace.flows.count == 1 && !hasTests, let only = workspace.flows.first {
            self.openFile(url: only)
        }
    }

    /// Opens an Adept file, or a flow's Adept file.
    private func openFile(url: URL) {
        self.openFile {
            return try self.documentManager.file(at: url)
        }
    }

    /// Shows the Adept file `find` gives, or why there isn't one.
    private func openFile(find: () throws -> AdeptFile) {
        self.saveNow()

        do {
            let file = try find()
            self.show(file: file)
            self.documentManager.remember(file: file)
        } catch {
            self.file = nil
            self.viewState = .failed(message: String(describing: error))
        }

        self.fileOpened?()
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
        guard let file = self.file, self.saveTask == nil, self.documentManager.modificationDate(of: file) != self.knownDate else {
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
        self.knownDate = self.documentManager.modificationDate(of: file)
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
            try self.documentManager.save(file: file)
            self.file = file
            self.knownDate = self.documentManager.modificationDate(of: file)
        } catch {
            self.viewState = .failed(message: String(describing: error))
        }
    }

    private func loadRecentPlaces() {
        self.recentPlaces = self.documentManager.recentPlaces()
    }
}
