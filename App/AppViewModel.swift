//
//  AppViewModel.swift
//  Adept
//
//  Created on 12/17/26.
//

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

    init() {
        self.settings = SettingsViewModel()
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

    /// The app's window appeared: reopens what was open last and finds the booted simulators.
    func start() async {
        self.document.openLast()
        await self.devices.refresh()

        // With no simulator booted, the Live Simulator shows a blank screen.
        if self.devices.selectedID == nil {
            await self.liveSimulator.show(udid: nil)
        }
    }

    /// The app came to the front: picks up edits made to the Adept file elsewhere, and simulators
    /// booted or shut down.
    func becameActive() {
        self.document.reloadIfChanged()

        Task {
            await self.devices.refresh()
        }
    }

    private func connect() {
        self.document.fileOpened = { [weak self] in
            Task {
                await self?.takes.refresh()
            }
        }

        self.devices.selectionChanged = { [weak self] udid in
            self?.document.uiTests.deviceChanged(udid: udid)

            Task {
                await self?.liveSimulator.show(udid: udid)
            }
        }

        self.recording.takeBegan = { [weak self] manual in
            self?.takes.stopPlaying()
            self?.liveSimulator.beginTake(manual: manual)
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
