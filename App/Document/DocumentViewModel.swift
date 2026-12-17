//
//  DocumentViewModel.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import Foundation
import UniformTypeIdentifiers

/// What's open: a project (a folder of flows and tests, an Xcode project or a single flow) and its Adept
/// file, which says which of its tests is picked and how touches look. The style editor edits that style,
/// and every change is saved to the file (in full, like every Adept file), so the CLI sees the same
/// settings.
@MainActor
@Observable
final class DocumentViewModel {

    enum ViewState: Equatable {

        // Nothing open yet.
        case none

        // A project is open, but none of its flows or tests is picked yet.
        case choosingFlow(workspace: String)

        // A flow or test is picked, or a file with only one thing to run is open.
        case open(name: String)

        // The file couldn't be opened or saved.
        case failed(message: String)
    }

    private(set) var viewState: ViewState = .none

    /// The Adept file that's open, once there's a test in it to run.
    var file: AdeptFile? {
        return self.openFile.flatMap { file in
            return file.hasTest ? file : nil
        }
    }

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

    /// The sheet asking where a project's settings and takes go, while it's showing.
    var projectSettings: ProjectSettingsViewModel?

    /// What was opened recently that still exists, newest first.
    private(set) var recentPlaces: [URL] = []

    /// Called after a file is opened or closed (not after saves), so the takes list can follow.
    @ObservationIgnored var fileOpened: (() -> Void)?

    // The Adept file that's open, whether or not one of its project's tests is picked.
    private var openFile: AdeptFile?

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

    /// Whether there's a file whose settings can be changed.
    var canChangeProjectSettings: Bool {
        return self.openFile != nil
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

        return file.settings.test == test && file.projectURL.path == project.standardizedFileURL.path
    }

    /// Whether an Android test is the one open.
    func isOpen(androidTest test: String, module: String, project: URL) -> Bool {
        guard let file = self.file, file.settings.runner == .instrumented else {
            return false
        }

        return file.settings.test == test && file.settings.module == module && file.projectURL.path == project.standardizedFileURL.path
    }

    /// Reopens what the app had open last. What can't be opened now (moved, deleted, never set up) is
    /// skipped: the app starts fresh rather than greeting the person with something they didn't ask for.
    func openLast() {
        let last = self.documentManager.lastSession()

        if let place = last.place {
            if let file = try? self.documentManager.projectFile(for: place) {
                self.open(project: place, file: file)
            }
        } else if let file = last.file, let opened = try? self.documentManager.openedFile(at: file), opened.project == nil {
            self.open(single: opened.file)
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

    // MARK: - Opening
    /// Opens anything Adept can: a folder, an Xcode project, a flow or an Adept file. A project that's
    /// opened for the first time is set up first.
    func open(url: URL) {
        self.saveNow()

        do {
            if AdeptFile.isAdeptFile(url: url) {
                let (file, project) = try self.documentManager.openedFile(at: url)

                if let project {
                    self.open(project: project, file: file)
                } else {
                    self.open(single: file)
                }

                return
            }

            try self.documentManager.check(project: url)

            if let file = try self.documentManager.projectFile(for: url) {
                self.open(project: url, file: file)
            } else if AdeptFile.isFlow(url: url), let file = try self.documentManager.ownFile(flow: url) {
                self.open(single: file)
            } else {
                self.setUp(project: url)
            }
        } catch {
            self.fail(error: error)
        }
    }

    /// Picks one of the project's flows.
    func open(flow: URL) {
        self.pick { file in
            return file.picking(flow: flow)
        }
    }

    /// Picks one of the project's UI tests.
    func open(test: String, project: URL, scheme: String) {
        self.pick { file in
            return file.picking(test: test, scheme: scheme, project: project)
        }
    }

    /// Picks one of the project's Android tests.
    func open(androidTest test: String, module: String, variant: String, project: URL) {
        self.pick { file in
            return file.picking(androidTest: test, module: module, variant: variant, project: project)
        }
    }

    /// Asks where a project's settings and takes go, then opens it.
    private func setUp(project: URL) {
        self.projectSettings = ProjectSettingsViewModel(purpose: .newProject(project)) { [weak self] file in
            self?.projectSettings = nil

            if let file {
                self?.open(project: project, file: file)
            }
        }
    }

    /// Opens a project, with the test picked last if it's still there.
    private func open(project: URL, file: AdeptFile) {
        self.workspace = nil

        switch self.documentManager.kind(of: project) {
        case .project:
            self.androidTests.load(folder: nil)
            self.uiTests.load(project: project)

        case .folder:
            self.workspace = MaestroWorkspace.load(folder: project)
            self.loadTests(folder: project)

        case .file:
            self.loadTests(folder: nil)
        }

        self.rememberOpened(url: project, place: project)

        if let only = self.onlyFlow(project: project) {
            self.show(file: file)
            self.open(flow: only)
            return
        }

        let isPickedHere = file.hasTest && self.contains(file: file) && (try? file.runner.checkTarget()) != nil
        self.show(file: isPickedHere ? file : file.pickingNothing())
        self.documentManager.remember(file: file)
        self.fileOpened?()
    }

    /// The flow to pick when there's nothing to choose: a flow opened by itself, or the only one in a
    /// folder with no tests.
    private func onlyFlow(project: URL) -> URL? {
        if AdeptFile.isFlow(url: project) {
            return project
        }

        guard let flows = self.workspace?.flows, flows.count == 1, self.uiTests.projects.isEmpty, self.androidTests.projects.isEmpty else {
            return nil
        }

        return flows[0]
    }

    /// Opens a file with only one thing to run: a manual recording, or a flow's or test's own file from
    /// before projects had one.
    private func open(single file: AdeptFile) {
        self.workspace = nil
        self.loadTests(folder: nil)
        self.rememberOpened(url: file.url, place: nil)

        do {
            try file.runner.checkTarget()
            self.show(file: file)
            self.documentManager.remember(file: file)
            self.fileOpened?()
        } catch {
            self.fail(error: error)
        }
    }

    /// Picks a test: saved in the project's file, so it's the one `adept take` runs too.
    private func pick(picking: (AdeptFile) -> AdeptFile) {
        self.saveNow()

        guard let picked = self.openFile.map(picking) else {
            return
        }

        do {
            try picked.runner.checkTarget()
            try self.documentManager.save(file: picked)
            self.show(file: picked)
            self.documentManager.remember(file: picked)
            self.fileOpened?()
        } catch {
            self.viewState = .failed(message: String(describing: error))
        }
    }

    /// Shows why something couldn't be opened, with nothing open.
    private func fail(error: Error) {
        self.openFile = nil
        self.workspace = nil
        self.loadTests(folder: nil)
        self.viewState = .failed(message: String(describing: error))
        self.fileOpened?()
    }

    private func rememberOpened(url: URL, place: URL?) {
        self.documentManager.remember(recent: url)
        self.documentManager.remember(place: place)
        self.loadRecentPlaces()
    }

    /// Finds the UI tests and Android tests in a folder (nil: none is open).
    private func loadTests(folder: URL?) {
        self.uiTests.load(folder: folder)
        self.androidTests.load(folder: folder)
    }

    /// Whether the test a file runs is in the project that's open.
    private func contains(file: AdeptFile) -> Bool {
        switch file.settings.runner {
        case .maestro:
            return self.workspace?.flows.contains(file.flowURL) == true

        case .xcuitest:
            return self.uiTests.projects.contains { project in
                return project.url.path == file.projectURL.path
            }

        case .instrumented:
            return self.androidTests.projects.contains { project in
                return project.url.path == file.projectURL.path
            }

        case .manual:
            return false
        }
    }

    // MARK: - Project settings
    /// Asks for a new manual recording's name and where it goes, then opens it (File ▸ New Manual
    /// Recording…).
    func newManualRecording() {
        self.projectSettings = ProjectSettingsViewModel(purpose: .newManualRecording) { [weak self] file in
            self?.projectSettings = nil

            if let file {
                self?.saveNow()
                self?.open(single: file)
            }
        }
    }

    /// Asks where the open file and its takes should be instead (File ▸ Project Settings…).
    func changeProjectSettings() {
        self.saveNow()

        guard let openFile = self.openFile else {
            return
        }

        self.projectSettings = ProjectSettingsViewModel(purpose: .change(openFile)) { [weak self] file in
            self?.projectSettings = nil

            if let file {
                self?.show(file: file)
                self?.documentManager.remember(file: file)
                self?.fileOpened?()
            }
        }
    }

    /// Closes what's open (File ▸ Close Project): back to the start screen, its tests no longer
    /// watched, and nothing reopened at the next launch.
    func close() {
        self.saveNow()
        self.openFile = nil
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
        guard let file = self.openFile, self.saveTask == nil, self.documentManager.modificationDate(of: file) != self.knownDate else {
            return
        }

        do {
            self.show(file: try AdeptFile.load(url: file.url))

            // `adept take` may have picked another test, which has its own takes.
            self.fileOpened?()
        } catch {
            self.viewState = .failed(message: String(describing: error))
        }
    }

    private func show(file: AdeptFile) {
        self.openFile = file
        self.knownDate = self.documentManager.modificationDate(of: file)
        self.editor.load(style: file.settings.style)
        self.viewState = file.hasTest ? .open(name: file.name) : .choosingFlow(workspace: file.name)
    }

    /// Saves shortly after the last change, so dragging a slider doesn't write the file 60 times
    /// a second.
    private func scheduleSave() {
        guard self.openFile != nil else {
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
        guard var file = self.openFile else {
            return
        }

        file.settings.style = self.editor.style

        do {
            try self.documentManager.save(file: file)
            self.openFile = file
            self.knownDate = self.documentManager.modificationDate(of: file)
        } catch {
            self.viewState = .failed(message: String(describing: error))
        }
    }

    private func loadRecentPlaces() {
        self.recentPlaces = self.documentManager.recentPlaces()
    }
}
