//
//  TakesViewModel.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import AppKit
import Foundation

/// The open Adept file's takes, and recording and exporting them. Every action runs the bundled
/// `adept` command, so the app does exactly what the CLI does.
@MainActor
@Observable
final class TakesViewModel {

    enum ViewState: Equatable {
        case idle

        // A take is running; `phase` is the CLI's phase (recording, running, stopping, rendering).
        case taking(phase: String)

        // An export is running.
        case exporting
    }

    private(set) var viewState: ViewState = .idle
    private(set) var takes: [CLITake] = []

    /// The take being played. Setting it loads the take into playback.
    var selectedTakeID: String? {
        didSet {
            if self.selectedTakeID != oldValue {
                self.playback.load(folder: self.selectedTakeID)
            }
        }
    }

    private(set) var devices: [SimulatorDevice] = []

    /// The simulator to record. Changing it changes the simulator the preview shows.
    var selectedDeviceID: String? {
        didSet {
            if self.selectedDeviceID != oldValue {
                self.deviceChanged?(self.selectedDeviceID)
            }
        }
    }

    /// Called when the chosen simulator changes.
    @ObservationIgnored var deviceChanged: ((String?) -> Void)?

    /// Called as a take starts, when its recording starts (with the moment), with each touch
    /// Maestro makes as it's read from the log, and when the take is over.
    @ObservationIgnored var takeBegan: (() -> Void)?
    @ObservationIgnored var recordingStarted: ((Date) -> Void)?
    @ObservationIgnored var touchArrived: ((Touch) -> Void)?
    @ObservationIgnored var takeEnded: (() -> Void)?

    /// Maestro's output during the current or last take.
    private(set) var maestroOutput: [String] = []

    /// Touches read from Maestro's log during the current take.
    private(set) var liveTouches = 0

    /// Rendering progress, 0 to 1.
    private(set) var progress = 0.0

    /// An error to show in an alert.
    var errorMessage: String?

    /// Warnings from the last take or export.
    private(set) var warnings: [String] = []

    /// Set when a Maestro driver is already running on the simulator, so the view can ask
    /// before stopping it.
    var isAskingToStopDriver = false

    private let document: DocumentViewModel
    private let playback: PlaybackViewModel
    private let cliManager = CLIManager()
    private let simulatorManager = SimulatorManager()

    @ObservationIgnored private var run: CLIRun?

    init(document: DocumentViewModel, playback: PlaybackViewModel) {
        self.document = document
        self.playback = playback
    }

    var isBusy: Bool {
        return self.viewState != .idle
    }

    var canTake: Bool {
        return self.document.file != nil && self.selectedDeviceID != nil && !self.isBusy
    }

    /// Whether Stop can still do anything: not once the take is stopping or rendering.
    var canStop: Bool {
        guard case .taking(let phase) = self.viewState else {
            return false
        }

        return phase == "recording" || phase == "running"
    }

    var canExport: Bool {
        return self.selectedTakeID != nil && !self.isBusy
    }

    /// Whether the selected take's videos were exported in a different style than the current one.
    var isSelectedTakeOutOfDate: Bool {
        guard let take = self.takes.first(where: { take in
            return take.id == self.selectedTakeID
        }) else {
            return false
        }

        return self.isOutOfDate(take: take)
    }

    /// Whether a take's videos were exported in a different style than the Adept file's current one.
    func isOutOfDate(take: CLITake) -> Bool {
        guard take.exported, let exported = take.exportedSettings, let current = self.document.file?.settings else {
            return false
        }

        return !exported.rendersSameAs(other: current)
    }

    var phaseText: String {
        switch self.viewState {
        case .idle:
            return ""

        case .taking(let phase):
            switch phase {
            case "recording":
                return "Starting the recording…"

            case "running":
                return "Running the flow…"

            case "stopping":
                return "Stopping the recording…"

            case "rendering":
                return "Rendering touches.mov and preview.mp4…"

            default:
                return "Taking…"
            }

        case .exporting:
            return "Rendering touches.mov and preview.mp4…"
        }
    }

    // MARK: - Lists
    func refreshDevices() async {
        do {
            self.devices = try await self.simulatorManager.bootedDevices()
        } catch {
            self.devices = []
        }

        let stillBooted = self.devices.contains { device in
            return device.udid == self.selectedDeviceID
        }

        if !stillBooted {
            self.selectedDeviceID = self.devices.first?.udid
        }
    }

    func refreshTakes() async {
        guard let file = self.document.file else {
            self.takes = []
            self.selectedTakeID = nil
            return
        }

        do {
            self.takes = try await self.cliManager.takes(file: file.url)
        } catch {
            self.takes = []
            self.errorMessage = String(describing: error)
        }

        let stillThere = self.takes.contains { take in
            return take.id == self.selectedTakeID
        }

        if !stillThere {
            self.selectedTakeID = nil
        }
    }

    // MARK: - Actions
    /// Starts a take on the chosen simulator. A Maestro driver already running there would make
    /// it fail, so that's asked about first.
    func startTake() async {
        guard let udid = self.selectedDeviceID, !self.isBusy else {
            return
        }

        if await self.simulatorManager.hasRunningDriver(udid: udid) {
            self.isAskingToStopDriver = true
            return
        }

        self.beginTake(stopRunningDriver: false)
    }

    /// The person agreed to stop the driver that was already running.
    func startTakeStoppingDriver() {
        self.beginTake(stopRunningDriver: true)
    }

    /// Stops the take early, as Ctrl-C would. What was recorded is kept and rendered.
    func stopTake() {
        guard self.canStop else {
            return
        }

        // Shown at once: the CLI's own report takes a moment to arrive.
        self.viewState = .taking(phase: "stopping")
        self.run?.interrupt()
    }

    /// Renders the selected take again with the current style.
    func export() {
        guard let folder = self.selectedTakeID, !self.isBusy else {
            return
        }

        self.document.saveNow()
        self.viewState = .exporting
        self.progress = 0
        self.warnings = []

        self.perform(arguments: ["overlay", folder]) { [weak self] _ in
            Task {
                await self?.refreshTakes()
                self?.playback.reload()
            }
        }
    }

    // MARK: - A take's menu
    /// Plays a take.
    func play(take: CLITake) {
        self.selectedTakeID = take.id
    }

    /// Exports a take (selecting it, so it's the one playing).
    func export(take: CLITake) {
        self.selectedTakeID = take.id
        self.export()
    }

    func showInFinder(take: CLITake) {
        let folder = URL(fileURLWithPath: take.folder)
        let preview = folder.appendingPathComponent("preview.mp4")
        let recording = folder.appendingPathComponent("recording.mov")
        let selected = FileManager.default.fileExists(atPath: preview.path) ? preview : recording
        NSWorkspace.shared.activateFileViewerSelecting([selected])
    }

    /// Opens `preview.mp4` in the default video player.
    func openPreview(take: CLITake) {
        NSWorkspace.shared.open(URL(fileURLWithPath: take.folder).appendingPathComponent("preview.mp4"))
    }

    func copyPath(take: CLITake) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(take.folder, forType: .string)
    }

    /// Moves a take to the Trash (through the CLI, like every action).
    func delete(take: CLITake) async {
        guard !self.isBusy else {
            return
        }

        // Playback holds the recording open, so let go of it first.
        if self.selectedTakeID == take.id {
            self.selectedTakeID = nil
        }

        do {
            _ = try await self.cliManager.result(arguments: ["delete", take.folder])
        } catch {
            self.errorMessage = String(describing: error)
        }

        await self.refreshTakes()
    }

    private func beginTake(stopRunningDriver: Bool) {
        guard let file = self.document.file, let udid = self.selectedDeviceID else {
            return
        }

        self.document.saveNow()
        self.selectedTakeID = nil
        self.viewState = .taking(phase: "recording")
        self.maestroOutput = []
        self.liveTouches = 0
        self.progress = 0
        self.warnings = []

        var arguments = ["take", file.url.path, "--device", udid]

        if stopRunningDriver {
            arguments.append("--stop-running-driver")
        }

        self.takeBegan?()

        self.perform(arguments: arguments) { [weak self] result in
            self?.takeEnded?()

            Task {
                await self?.refreshTakes()

                if let folder = result?.take {
                    self?.selectedTakeID = folder
                }
            }
        }
    }

    /// Runs a CLI command, following its events, then calls `finished` with its result (nil if
    /// it failed).
    private func perform(arguments: [String], finished: @escaping (CLIEvent?) -> Void) {
        let run: CLIRun

        do {
            run = try self.cliManager.run(arguments: arguments)
        } catch {
            self.viewState = .idle
            self.errorMessage = "Couldn't run \(self.cliManager.executable.path): \(error.localizedDescription)"
            return
        }

        self.run = run

        Task {
            var result: CLIEvent?

            for await event in run.events {
                if event.event == "result" {
                    result = event
                }

                self.handle(event: event)
            }

            self.run = nil
            self.viewState = .idle
            finished(result)
        }
    }

    private func handle(event: CLIEvent) {
        switch event.event {
        case "phase":
            if case .taking(let current) = self.viewState, let phase = event.phase {

                // Once stopping, a late report of an earlier phase doesn't take it back.
                let stopped = current == "stopping" || current == "rendering"
                let earlier = phase == "recording" || phase == "running"

                if !(stopped && earlier) {
                    self.viewState = .taking(phase: phase)
                }
            }

        case "recordingStarted":
            if let time = event.time {
                self.recordingStarted?(time)
            }

        case "maestro":
            if let line = event.line {
                self.maestroOutput.append(line)
            }

        case "touch":
            self.liveTouches += 1

            if let touch = event.touch {
                self.touchArrived?(touch)
            }

        case "progress":
            self.progress = event.progress ?? self.progress

        case "warning":
            if let message = event.message {
                self.warnings.append(message)
            }

        case "error":
            self.errorMessage = event.message

        default:
            break
        }
    }
}
