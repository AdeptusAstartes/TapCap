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
    let centerLayout: CenterLayoutViewModel
    let settings: SettingsViewModel
    let welcome: WelcomeViewModel

    private let statusBarManager = StatusBarManager()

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
        self.centerLayout = CenterLayoutViewModel()
        self.playback = PlaybackViewModel()
        self.devices = DevicesViewModel()
        self.styleEditor = StyleEditorViewModel()
        self.stylePreview = StylePreviewViewModel(editor: self.styleEditor)
        self.document = DocumentViewModel(editor: self.styleEditor)
        self.recording = RecordingViewModel(document: self.document, devices: self.devices, settings: self.settings)
        self.takes = TakesViewModel(document: self.document, playback: self.playback, recording: self.recording)
        self.liveSimulator = LiveSimulatorViewModel(editor: self.styleEditor, settings: self.settings)
        self.connect()
    }

    /// The app's window appeared: welcomes a first launch, reopens what was open last and finds the
    /// running devices.
    func start() async {
        self.welcome.showIfFirstLaunch()
        self.document.openLast()
        await self.refreshDevices()

        // With no device running, the Live Simulator shows a blank screen.
        if self.devices.selectedID == nil {
            await self.liveSimulator.show(device: nil)
        }
    }

    /// The app came to the front: picks up edits made to the TapCap file elsewhere, a tool installed
    /// meanwhile, and devices started or shut down.
    func becameActive() {
        self.document.reloadIfChanged()
        self.recording.checkTool()
        self.welcome.becameActive()

        Task {
            await self.refreshDevices()
        }
    }

    /// TapCap is quitting: the device gets its own status bar back.
    func quitting() async {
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
            self?.recording.checkTool()
            self?.updateStatusBar()
            self?.devices.offer(platforms: self?.document.file?.runner.platforms ?? DevicePlatform.allCases)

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

        self.recording.takeBegan = { [weak self] runner in
            self?.takes.stopPlaying()
            self?.liveSimulator.beginTake(runner: runner)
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

        self.recording.renderEnded = { [weak self] in
            Task {
                await self?.takes.renderEnded()
            }
        }
    }
}
