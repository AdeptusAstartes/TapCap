//
//  AppViewModel.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation

/// Creates the app's ViewModels once and connects them: what one does that another has to follow is
/// all here, so the ViewModels themselves know as little of each other as they can.
@MainActor
@Observable
final class AppViewModel {
    let document: DocumentViewModel
    let devices: DevicesViewModel
    let recording: RecordingViewModel
    let takes: TakesViewModel
    let playback: PlaybackViewModel
    let liveSimulator: LiveSimulatorViewModel
    let styleEditor: StyleEditorViewModel
    let stylePreview: StylePreviewViewModel
    let takePreview: TakePreviewViewModel
    let centerLayout: CenterLayoutViewModel
    let settings: SettingsViewModel
    let welcome: WelcomeViewModel
    let updates: UpdatesViewModel

    private let statusBarManager = StatusBarManager()
    private let cliManager = CLIManager()

    /// Says when an AI agent has started something.
    @ObservationIgnored private var agentWatcher: FileWatcher?

    /// The agent's work shown last, so each is only shown once: its file changes all the while.
    @ObservationIgnored private var shownAgentWork: UUID?

    /// The window's, for Edit ▸ Undo: changes to the project file, and moving takes to the Trash.
    @ObservationIgnored weak var undoManager: UndoManager? {
        didSet {
            self.document.undoManager = self.undoManager
            self.takes.undoManager = self.undoManager
        }
    }

    init() {
        self.settings = SettingsViewModel()
        self.welcome = WelcomeViewModel()
        self.updates = UpdatesViewModel()
        self.centerLayout = CenterLayoutViewModel()
        self.playback = PlaybackViewModel()
        self.devices = DevicesViewModel()
        self.styleEditor = StyleEditorViewModel()
        self.stylePreview = StylePreviewViewModel(editor: self.styleEditor)
        self.takePreview = TakePreviewViewModel(editor: self.styleEditor)
        self.document = DocumentViewModel(editor: self.styleEditor)
        self.recording = RecordingViewModel(document: self.document, devices: self.devices, settings: self.settings)
        self.takes = TakesViewModel(document: self.document, playback: self.playback, takePreview: self.takePreview,
                                    recording: self.recording)
        self.liveSimulator = LiveSimulatorViewModel(editor: self.styleEditor, settings: self.settings)
        self.connect()
    }

    /// The app's window appeared: welcomes someone new, reopens what was open last, and finds the
    /// running devices.
    func start() async {
        self.welcome.showIfNeeded()
        self.document.openLast()
        await self.refreshDevices()

        // With no device running, the Live Simulator shows a blank screen.
        if self.devices.selectedID == nil {
            await self.liveSimulator.show(device: nil)
        }

        self.agentWatcher = self.cliManager.watchAgents { [weak self] in
            Task {
                await self?.showAgentWork()
            }
        }

        // An agent's take may be what opened TapCap.
        await self.showAgentWork()
    }

    /// Shows the take or render an AI agent has started, in place of whatever was open. Not private, so tests can
    /// call it without the rest of `start`.
    func showAgentWork() async {
        // Taken even while recording, so it isn't shown late.
        let preview = AgentPreview.next()

        guard !self.recording.isBusy else {
            return
        }

        if let preview {
            await self.showPreview(file: preview)
            return
        }

        // Nothing going on: an agent may have moved takes to the Trash.
        guard let work = AgentWork.current() else {
            await self.takes.refresh()
            return
        }

        guard work.id != self.shownAgentWork else {
            return
        }

        self.shownAgentWork = work.id

        self.document.open(agentFile: work.file)
        await self.devices.refresh()

        if let device = work.device {
            self.devices.selectedID = device
        }

        // A render replaces the videos of a take, which may not be the one that's playing.
        if let take = work.take {
            await self.takes.takeEnded(folder: URL(filePath: take))
        }

        self.recording.show(agentWork: work)
    }

    /// Shows a project's take in the Preview, in the style an AI agent just gave it.
    private func showPreview(file: URL) async {
        self.document.open(agentFile: file)
        self.styleEditor.refreshPresets()
        await self.takes.selectNewestIfNone()

        if self.takes.playingID != nil {
            self.centerLayout.show(mode: .preview)
        }
    }

    /// The app came to the front: picks up edits made to the TapCap file elsewhere, devices started or shut down, and
    /// takes duplicated or deleted in the Finder.
    func becameActive() {
        self.document.reloadIfChanged()
        self.styleEditor.refreshPresets()
        self.welcome.becameActive()

        Task {
            await self.refreshDevices()
        }

        // A take being made lists them when it ends.
        if !self.recording.isBusy {
            Task {
                await self.takes.refresh()
            }
        }
    }

    /// Files dropped on the window, or opened from the Finder: presets to add to the person's own, or a project.
    /// Never both: picking a preset changes the open project's style, and which project that should be isn't clear.
    ///
    /// - Returns: whether they were accepted.
    @discardableResult
    func opened(urls: [URL]) -> Bool {
        let presets = urls.filter { url in
            return PresetManager.isPreset(url: url)
        }

        if presets.isEmpty {

            // TapCap has one window, so only one project opens.
            guard let project = urls.first else {
                return false
            }

            // What's running belongs to the project that's open.
            guard !self.recording.isBusy else {
                self.recording.errorMessage = String(localized: .projectErrorBusy)
                return false
            }

            self.document.dropped(url: project)
            return true
        }

        guard presets.count == urls.count else {
            self.styleEditor.errorMessage = String(localized: .stylePresetErrorWithProject)
            return false
        }

        self.styleEditor.importPresets(from: presets)
        return true
    }

    /// TapCap is quitting: a paused preview stops, and the device gets its own status bar back.
    func quitting() async {

        // Held, a preview would wait forever.
        if self.recording.isPaused {
            self.recording.stopTake()
        }

        await self.statusBarManager.show(overridden: false, device: nil)
    }

    /// The device's status bar is overridden while the open project asks for it, so the Live Simulator
    /// shows what a take will record.
    private func updateStatusBar() {
        Task {
            await self.statusBarManager.show(overridden: self.document.overridesStatusBar, device: self.devices.selected)
        }
    }

    private func refreshDevices() async {
        await self.devices.refresh()
        self.document.uiTests.deviceChanged(udid: self.devices.testSimulator?.id)
    }

    private func connect() {
        self.document.fileOpened = { [weak self] in
            self?.updateStatusBar()
            self?.devices.offer(platforms: self?.document.file?.settings.runner.platforms ?? DevicePlatform.allCases)

            Task {
                await self?.takes.refresh()
            }
        }

        self.document.overridesStatusBarChanged = { [weak self] in
            self?.updateStatusBar()
        }

        self.devices.selectionChanged = { [weak self] device in
            self?.updateStatusBar()
            self?.document.uiTests.deviceChanged(udid: self?.devices.testSimulator?.id)

            Task {
                await self?.liveSimulator.show(device: device)
            }
        }

        // The style panel marks how the style differs from the take playing.
        self.styleEditor.takeStyle = { [weak self] in
            return self?.takes.playingRenderedStyle
        }

        self.settings.androidSDK.changed = { [weak self] in
            Task {
                await self?.refreshDevices()
            }
        }

        self.takes.customPresets = { [weak self] in
            return self?.styleEditor.customPresets ?? []
        }

        self.styleEditor.isLocked = { [weak self] in
            return self?.recording.isTaking ?? false
        }

        // The center follows the take: selecting one shows it rendered (never a preview, which is chosen each
        // time), and with none selected it shows the device. A take starting stops playing, so it shows the device.
        self.takes.playingChanged = { [weak self] takeID in

            // From here on, the style is compared with this take.
            if takeID != nil {
                self?.styleEditor.forgetHeldStyle()
            }

            self?.centerLayout.show(mode: takeID == nil ? .device : .rendered)
        }

        self.recording.takeBegan = { [weak self] runner, isPreview in

            // Before the take stops playing, while its style is still known.
            if isPreview {
                self?.styleEditor.previewBegan()
            }

            self?.takes.stopPlaying()

            // Also when no take was playing, and the center was on one of a take's views.
            self?.centerLayout.show(mode: .device)
            self?.liveSimulator.beginTake(runner: runner, isPreview: isPreview)
        }

        self.recording.recordingStarted = { [weak self] time in
            self?.liveSimulator.recordingStarted(at: time)
        }

        self.recording.touchArrived = { [weak self] touch, id in
            self?.liveSimulator.showTakeTouch(touch: touch, id: id)
        }

        self.recording.takeEnded = { [weak self] folder in
            self?.liveSimulator.endTake()

            Task {
                await self?.statusBarManager.reapply()
            }

            Task {
                await self?.takes.takeEnded(folder: folder)
            }
        }

        // A render shows its progress, then the video it made, in place of a preview.
        self.recording.renderBegan = { [weak self] in
            self?.centerLayout.show(mode: .rendered)
        }

        self.recording.renderEnded = { [weak self] in
            Task {
                await self?.takes.renderEnded()
            }
        }
    }
}
