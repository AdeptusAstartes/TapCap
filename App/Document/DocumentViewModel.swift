//
//  DocumentViewModel.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import class AppKit.NSEvent
import Foundation
import UniformTypeIdentifiers

/// What's open: a project (a folder of flows and tests, an Xcode project, or a single flow) and its TapCap
/// file, which says which of its tests is picked and how touches look. The style editor edits that style,
/// and every change is saved to the file (in full, like every TapCap file), so the CLI sees the same
/// settings.
@MainActor
@Observable
final class DocumentViewModel {

    /// What the Open panel is choosing.
    enum Chooser {

        /// What a new project records: a folder of flows, an Xcode or Android project, or a single flow.
        case newProject

        /// An existing project's TapCap file.
        case existingProject
    }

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

    /// The TapCap file that's open, once there's a test in it to run.
    var file: TapCapFile? {
        return self.openFile.flatMap { file in
            return file.hasTest ? file : nil
        }
    }

    /// The folders of flows in the project, if it's flows that are being recorded.
    private(set) var workspaces: [MaestroWorkspace] = []

    /// The project's UI tests, if it's those that are being recorded.
    let uiTests = UITestsViewModel()

    /// The project's Android tests, if it's those that are being recorded.
    let androidTests = AndroidTestsViewModel()

    /// Whether the Open panel is showing.
    var isChoosingFile = false

    /// What that panel is for.
    private(set) var chooser = Chooser.newProject

    /// A place chosen for a new project that already is one, while TapCap asks whether to open it instead.
    var existingProject: URL?

    /// The sheet asking where a project's settings and takes go, while it's showing.
    var projectSettings: ProjectSettingsViewModel?

    /// What was opened recently that still exists, newest first.
    private(set) var recentPlaces: [URL] = []

    /// Called after a file is opened or closed (not after saves), so the takes list can follow.
    @ObservationIgnored var fileOpened: (() -> Void)?

    /// Called when the status bar override is turned on or off, so the device can follow at once.
    @ObservationIgnored var overridesStatusBarChanged: (() -> Void)?

    // The TapCap file that's open, whether or not one of its project's tests is picked.
    private var openFile: TapCapFile?

    private let editor: StyleEditorViewModel
    private let documentManager = DocumentManager()

    @ObservationIgnored private var saveTask: Task<Void, Never>?

    /// The window's, for Edit ▸ Undo. Set by the app.
    @ObservationIgnored weak var undoManager: UndoManager?

    // What can be undone, as it was last saved: the start of the next change's undo.
    @ObservationIgnored private var saved: UndoableSettings?

    // Says when the open project's flows may have changed.
    @ObservationIgnored private var flowWatcher: FileWatcher?

    // The file's modification date as of the last read or write, to notice edits made elsewhere.
    @ObservationIgnored private var knownDate: Date?

    var title: String {
        switch self.viewState {
        case .none:
            return String(localized: .appName)

        case .choosingFlow(let workspace):
            return workspace

        case .open(let name):
            return name

        case .failed:
            return String(localized: .appName)
        }
    }

    /// The kind of test being recorded in the open project.
    var runner: RunnerKind? {
        return self.openFile?.settings.runner
    }

    /// The open flow's file, for showing which flow is selected.
    var flowURL: URL? {
        guard let file = self.file, file.settings.runner == .maestro else {
            return nil
        }

        return file.flowURL
    }

    /// What the Open panel offers: for a new project, a folder, an Xcode project or workspace (packages: folders
    /// that open as one file) or a single flow; for an existing one, project files (`.tapcap`, and `.tapcap.json`
    /// from before they had a type of their own, offered as JSON).
    var openableTypes: [UTType] {
        switch self.chooser {
        case .newProject:
            return [.folder] + ["xcodeproj", "xcworkspace", "yaml", "yml"].compactMap { fileExtension in
                return UTType(filenameExtension: fileExtension)
            }

        case .existingProject:
            return [UTType(filenameExtension: "tapcap"), .json].compactMap { type in
                return type
            }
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
            if let file = try? self.documentManager.projectFile(for: place), let contents = try? self.documentManager.contents(of: place) {
                self.open(project: place, file: file, contents: contents)
            }
        } else if let file = last.file, let opened = try? self.documentManager.openedFile(at: file), opened.project == nil {
            self.open(single: opened.file)
        }
    }

    /// Shows the Open panel for what a new project records: the folder with the Maestro flows, the Android
    /// project, the Xcode project with the UI tests, or a single flow (File ▸ New Project…).
    func chooseNewProject() {
        self.chooser = .newProject
        self.isChoosingFile = true
    }

    /// Shows the Open panel for an existing project's TapCap file (File ▸ Open Project…).
    func chooseExistingProject() {
        self.chooser = .existingProject
        self.isChoosingFile = true
    }

    /// Something was chosen in the Open panel.
    func chose(url: URL) {
        switch self.chooser {
        case .newProject:
            self.newProject(url: url)

        case .existingProject:
            self.open(url: url)
        }
    }

    /// Something was dropped on the window: a TapCap file opens its project; anything else starts a new one.
    func dropped(url: URL) {
        if TapCapFile.isTapCapFile(url: url) {
            self.open(url: url)
        } else {
            self.newProject(url: url)
        }
    }

    /// Sets up a new project for a folder, an Xcode project, or a single flow. One that's already a project
    /// isn't made a second time: TapCap asks whether to open it instead (`existingProject`).
    func newProject(url: URL) {
        do {
            var exists = try self.documentManager.projectFile(for: url) != nil

            if !exists && TapCapFile.isFlow(url: url) {
                exists = try self.documentManager.ownFile(flow: url) != nil
            }

            if exists {
                self.existingProject = url
                return
            }

            self.saveNow()
            self.setUp(project: url, contents: try self.documentManager.contents(of: url))
        } catch {
            self.fail(error: error)
        }
    }

    /// Opens the project that was chosen for a new one, as asked.
    func openExistingProject() {
        if let url = self.existingProject {
            self.existingProject = nil
            self.open(url: url)
        }
    }

    // MARK: - Opening
    /// Opens anything TapCap can: a folder, an Xcode project, a flow, or a TapCap file. A project that's
    /// opened for the first time is set up first.
    func open(url: URL) {
        self.saveNow()

        do {
            if TapCapFile.isTapCapFile(url: url) {
                let (file, project) = try self.documentManager.openedFile(at: url)

                if let project {
                    self.open(project: project, file: file, contents: try self.documentManager.contents(of: project))
                } else {
                    self.open(single: file)
                }

                return
            }

            let contents = try self.documentManager.contents(of: url)

            if let file = try self.documentManager.projectFile(for: url) {
                self.open(project: url, file: file, contents: contents)
            } else if TapCapFile.isFlow(url: url), let file = try self.documentManager.ownFile(flow: url) {
                self.open(single: file)
            } else {
                self.setUp(project: url, contents: contents)
            }
        } catch {
            self.fail(error: error)
        }
    }

    /// Opens the project an AI agent is working on, or picks up what it changed if it's open already.
    func open(agentFile url: URL) {
        if self.file?.url.path == url.path {
            self.reloadIfChanged()
        } else {
            self.open(url: url)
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

    /// Asks where a project's settings and takes go, and which kind of test to record if it has more
    /// than one, then opens it.
    private func setUp(project: URL, contents: ProjectContents) {
        self.projectSettings = ProjectSettingsViewModel(purpose: .newProject(project, contents)) { [weak self] file in
            self?.projectSettings = nil

            if let file {
                self?.open(project: project, file: file, contents: contents)
            }
        }
    }

    /// Opens a project, with the test picked last if it's still there.
    private func open(project: URL, file: TapCapFile, contents: ProjectContents) {

        // The kind chosen for it may be gone since.
        let runner = contents.runners.contains(file.settings.runner) ? file.settings.runner : contents.runners.first ?? .maestro
        let file = file.choosing(runner: runner)
        self.list(runner: runner, contents: contents)

        if runner == .maestro && !TapCapFile.isFlow(url: project) {
            self.watchFlows(project: project)
        }

        self.rememberOpened(url: project, place: project)

        if let only = self.onlyFlow(project: project, contents: contents) {
            self.undoManager?.removeAllActions()
            self.show(file: file)
            self.open(flow: only)
            return
        }

        let isPickedHere = file.hasTest && self.contains(file: file) && (try? file.runner.checkTarget()) != nil
        self.undoManager?.removeAllActions()
        self.show(file: isPickedHere ? file : file.pickingNothing())
        self.documentManager.remember(file: file)
        self.fileOpened?()
    }

    /// The flow to pick when there's nothing to choose: a flow opened by itself, or the only one in a
    /// folder with no other tests.
    private func onlyFlow(project: URL, contents: ProjectContents) -> URL? {
        if TapCapFile.isFlow(url: project) {
            return project
        }

        let flows = contents.workspaces.flatMap(\.allFlows)
        return contents.runners == [.maestro] && flows.count == 1 ? flows[0] : nil
    }

    /// Opens a file with only one thing to run: a manual recording, or a flow's or test's own file from
    /// before projects had one.
    private func open(single file: TapCapFile) {
        self.list()
        self.rememberOpened(url: file.url, place: nil)

        do {
            try file.runner.checkTarget()
            self.undoManager?.removeAllActions()
            self.show(file: file)
            self.documentManager.remember(file: file)
            self.fileOpened?()
        } catch {
            self.fail(error: error)
        }
    }

    /// Picks a test: saved in the project's file, so it's the one `tapcap take` runs too.
    private func pick(picking: (TapCapFile) -> TapCapFile) {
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
        self.list()
        self.viewState = .failed(message: String(describing: error))
        self.fileOpened?()
    }

    private func rememberOpened(url: URL, place: URL?) {
        self.documentManager.remember(recent: url)
        self.documentManager.remember(place: place)
        self.loadRecentPlaces()
    }

    /// Lists the chosen kind of test in a project, and only that kind: listing UI tests builds them. With
    /// no contents, nothing is listed.
    private func list(runner: RunnerKind = .maestro, contents: ProjectContents = ProjectContents()) {
        self.flowWatcher = nil
        self.workspaces = runner == .maestro ? contents.workspaces : []
        self.uiTests.load(projects: runner == .xcuitest ? contents.xcodeProjects : [])
        self.androidTests.load(projects: runner == .instrumented ? contents.androidProjects : [])
    }

    /// Lists the project's flows again whenever something in its folder changes: flows added, renamed, or
    /// deleted, or a `config.yaml` that picks others.
    private func watchFlows(project: URL) {
        self.flowWatcher = FileWatcher(paths: [project], since: FileWatcher.now) { [weak self] in
            self?.refreshFlows(project: project)
        }

        // They were first read before the watching began, and the setup sheet may have been open since.
        self.refreshFlows(project: project)
    }

    private func refreshFlows(project: URL) {
        let workspaces = MaestroWorkspace.find(in: project)

        if workspaces != self.workspaces {
            self.workspaces = workspaces
        }
    }

    /// Whether the test a file runs is in the project that's open.
    private func contains(file: TapCapFile) -> Bool {
        switch file.settings.runner {
        case .maestro:
            return self.workspaces.contains { workspace in
                return workspace.allFlows.contains(file.flowURL)
            }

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

        let project = openFile.workspaceURL
        let contents = project.map(ProjectContents.find(in:)) ?? ProjectContents()

        self.projectSettings = ProjectSettingsViewModel(purpose: .change(openFile, contents)) { [weak self] file in
            self?.projectSettings = nil

            if let file, let project {
                self?.open(project: project, file: file, contents: contents)
            } else if let file {
                self?.open(single: file)
            }
        }
    }

    /// Closes what's open (File ▸ Close Project): back to the start screen, its tests no longer
    /// watched, and nothing reopened at the next launch.
    func close() {
        self.saveNow()
        self.undoManager?.removeAllActions()
        self.openFile = nil
        self.list()
        self.documentManager.forgetSession()
        self.viewState = .none
        self.fileOpened?()
    }

    func clearRecentPlaces() {
        self.documentManager.clearRecentPlaces()
        self.loadRecentPlaces()
    }

    /// Whether the device's status bar is overridden (a fixed time, full battery, and signal) while this project
    /// is open, and in its takes. Saved in the TapCap file, so `tapcap take` does the same. False with nothing open.
    var overridesStatusBar: Bool {
        return self.openFile?.settings.overrideStatusBar ?? false
    }

    func set(overridesStatusBar: Bool) {
        self.change(action: overridesStatusBar ? .undoStatusBarOn : .undoStatusBarOff) { settings in
            settings.overrideStatusBar = overridesStatusBar
        }

        self.overridesStatusBarChanged?()
    }

    /// The videos each take makes besides its own (see `VideoOutput`), in the order they're listed.
    var outputs: [VideoOutput] {
        return self.openFile?.settings.outputs ?? []
    }

    /// What the toolbar's Outputs button says: what each take makes, starting with the original videos, which are
    /// always made. "Outputs: Original, App Store", "Outputs: Original + 2 more". Outputs that takes on the platform
    /// don't make are left out; with nil, all are named.
    func outputsSummary(platform: DevicePlatform?) -> String {
        let made = self.outputs.filter { output in
            guard let platform = platform else {
                return true
            }

            return output.isMade(platform: platform)
        }

        let names = ([Take.originalFolderName] + made.map(\.shortTitle)).map { name in
            return String(localized: .core(name: name))
        }

        if names.count > 2 {
            return String(localized: .outputsSummaryMore(name: names[0], count: names.count - 1))
        }

        return String(localized: .outputsSummary(names: names.joined(separator: ", ")))
    }

    func set(output: VideoOutput, included: Bool) {
        var outputs = Set(self.outputs)

        if included {
            outputs.insert(output)
        } else {
            outputs.remove(output)
        }

        self.change(action: .undoOutputs) { settings in
            settings.outputs = VideoOutput.sorted(outputs: outputs)
        }
    }

    /// The color around the screen in an output whose shape it doesn't fill.
    var letterboxColor: RGBColor {
        return self.openFile.flatMap { file in
            return RGBColor(hex: file.settings.letterboxColor)
        } ?? RGBColor(red: 0, green: 0, blue: 0)
    }

    func set(letterboxColor: RGBColor) {
        self.change(action: .undoLetterboxColor) { settings in
            settings.letterboxColor = letterboxColor.hex
        }
    }

    /// Whether the combined video has a click on each beat. It only does if the flow has a beat (`hasBeat`).
    var hasClickTrack: Bool {
        return self.openFile?.settings.clickTrack ?? false
    }

    /// Whether the flow that's picked says its touches are on a beat.
    var hasBeat: Bool {
        return self.openFile.flatMap(Beat.load) != nil
    }

    func set(hasClickTrack: Bool) {
        self.change(action: hasClickTrack ? .undoClickTrackOn : .undoClickTrackOff) { settings in
            settings.clickTrack = hasClickTrack
        }
    }

    /// Changes a setting and writes the file now, after any style change still waiting to be, so each can be
    /// undone on its own.
    private func change(action: LocalizedStringResource, settings change: (inout TapCapSettings) -> Void) {
        self.saveNow()

        guard var file = self.openFile else {
            return
        }

        self.registerUndo(action: action)
        change(&file.settings)
        self.openFile = file
        self.save()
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

    /// Picks up edits made to the file outside the app (in an editor, or by `tapcap edit`).
    func reloadIfChanged() {
        guard let file = self.openFile, self.saveTask == nil, self.documentManager.modificationDate(of: file) != self.knownDate else {
            return
        }

        do {
            let changed = try TapCapFile.load(url: file.url)

            // `tapcap take` may have picked a test of another kind, which has to be listed first.
            if let project = changed.workspaceURL, changed.settings.runner != file.settings.runner {
                self.open(project: project, file: changed, contents: try self.documentManager.contents(of: project))
                return
            }

            // Or another test of the same kind, which has its own takes. Edited elsewhere, the file's earlier
            // states can't be undone to.
            self.undoManager?.removeAllActions()
            self.show(file: changed)
            self.fileOpened?()
        } catch {
            self.viewState = .failed(message: String(describing: error))
        }
    }

    private func show(file: TapCapFile) {

        // Another project's style says nothing about this one's.
        if file.url != self.openFile?.url {
            self.editor.forgetHeldStyle()
        }

        self.openFile = file
        self.knownDate = self.documentManager.modificationDate(of: file)
        self.saved = UndoableSettings(settings: file.settings)
        self.editor.load(style: file.settings.style)
        self.viewState = file.hasTest ? .open(name: file.name) : .choosingFlow(workspace: file.name)
    }

    /// Saves shortly after the last change, so dragging a slider doesn't write the file 60 times
    /// a second.
    private func scheduleSave() {
        guard self.openFile != nil else {
            return
        }

        // A control can report the value it already has (a slider, when it's pressed): nothing to save or undo.
        if self.saveTask == nil && self.editor.style == self.saved?.style {
            return
        }

        // The first change since the last save starts the undo, named for it (a drag goes on changing the same
        // setting); the rest of the drag joins it.
        if self.saveTask == nil, var changed = self.saved {
            changed.style = self.editor.style
            self.registerUndo(action: self.saved?.change(to: changed))
        }

        self.saveTask?.cancel()
        self.saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))

            // A drag isn't over until the mouse is up, however long it pauses: it's saved, and undone, as one.
            while NSEvent.pressedMouseButtons != 0 && !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
            }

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
            self.saved = UndoableSettings(settings: file.settings)
        } catch {
            self.viewState = .failed(message: String(describing: error))
        }
    }

    // MARK: - Undo
    /// Makes the next change undoable, back to the settings as last saved. Named as it's registered: macOS
    /// names a step only while it's being made, and a name set later starts an empty step of its own.
    private func registerUndo(action: LocalizedStringResource?) {
        guard let saved = self.saved, let undoManager = self.undoManager else {
            return
        }

        undoManager.registerUndo(withTarget: self) { target in
            target.restore(settings: saved)
        }

        undoManager.setActionName(action.map { name in
            return String(localized: name)
        } ?? "")
    }

    /// Puts settings back, for Undo or Redo, making the change they replace undoable in turn.
    private func restore(settings: UndoableSettings) {
        self.saveNow()

        guard var file = self.openFile, let current = self.saved else {
            return
        }

        self.registerUndo(action: settings.change(to: current))
        settings.apply(to: &file.settings)
        self.openFile = file
        self.editor.load(style: settings.style)
        self.save()

        if settings.overrideStatusBar != current.overrideStatusBar {
            self.overridesStatusBarChanged?()
        }
    }

    private func loadRecentPlaces() {
        self.recentPlaces = self.documentManager.recentPlaces()
    }
}

/// What Edit ▸ Undo can take back in a project's file: everything the window changes but which test is picked,
/// which is choosing rather than changing.
private struct UndoableSettings: Equatable {
    var style: TouchStyle
    var outputs: [VideoOutput]
    var letterboxColor: String
    var overrideStatusBar: Bool
    var clickTrack: Bool

    init(settings: TapCapSettings) {
        self.style = settings.style
        self.outputs = settings.outputs
        self.letterboxColor = settings.letterboxColor
        self.overrideStatusBar = settings.overrideStatusBar
        self.clickTrack = settings.clickTrack
    }

    func apply(to settings: inout TapCapSettings) {
        settings.style = self.style
        settings.outputs = self.outputs
        settings.letterboxColor = self.letterboxColor
        settings.overrideStatusBar = self.overrideStatusBar
        settings.clickTrack = self.clickTrack
    }

    /// What the change from these settings to others is called in Edit ▸ Undo: "Change Color".
    func change(to other: UndoableSettings) -> LocalizedStringResource {
        if self.outputs != other.outputs {
            return .undoOutputs
        }

        if self.letterboxColor != other.letterboxColor {
            return .undoLetterboxColor
        }

        if self.overrideStatusBar != other.overrideStatusBar {
            return other.overrideStatusBar ? .undoStatusBarOn : .undoStatusBarOff
        }

        if self.clickTrack != other.clickTrack {
            return other.clickTrack ? .undoClickTrackOn : .undoClickTrackOff
        }

        if self.style.indicator != other.style.indicator {
            return .undoStyle
        }

        if self.style.color != other.style.color {
            return .undoColor
        }

        if self.style.touchSize != other.style.touchSize {
            return .undoTouchSize
        }

        if self.style.effects != other.style.effects {
            return .undoEffects
        }

        return .undoStyleSettings
    }
}
