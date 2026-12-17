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

    /// Folders that look like takes but can't be read: shown, never hidden.
    private(set) var unreadableTakes: [CLIUnreadableTake] = []

    /// What the sidebar has selected: takes (by their folders) and takes' videos (by their paths).
    /// With one selected, it plays (a take plays its combined video); with several, playback stays
    /// as it was, and they can be moved to the Trash together.
    var selection: Set<String> = [] {
        didSet {
            if self.selection != oldValue {
                self.selectionChanged()
            }
        }
    }

    /// The take playing, and which of its videos.
    private(set) var selectedTakeID: String?
    private(set) var selectedVideo: TakeVideo = .combined

    /// What the player is playing, as "Dec 16, 2026 at 10:35:26 AM · Combined", or nil.
    var playingDescription: String? {
        guard let take = self.takes.first(where: { take in
            return take.id == self.selectedTakeID
        }) else {
            return nil
        }

        let when = take.recordingStart.formatted(date: .abbreviated, time: .standard)
        return "\(when) · \(self.selectedVideo.title)"
    }

    /// Takes expanded in the sidebar to show their videos.
    var expandedTakes: Set<String> = []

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
    /// the test makes as it's read, and when the take is over.
    @ObservationIgnored var takeBegan: ((Bool) -> Void)?
    @ObservationIgnored var recordingStarted: ((Date) -> Void)?
    @ObservationIgnored var touchArrived: ((Touch, Int) -> Void)?
    @ObservationIgnored var takeEnded: (() -> Void)?

    /// The test's output during the current or last take.
    private(set) var output: [String] = []

    /// Whether the last take's flow or test failed (not passed, and not stopped).
    private(set) var lastTakeFailed = false

    /// The output's newest line, for the status line.
    var latestOutputLine: String? {
        return self.output.last
    }

    /// How many touches have been read during the current take.
    var liveTouches: Int {
        return self.liveTouchIDs.count
    }

    private var liveTouchIDs: Set<Int> = []

    /// Rendering progress, 0 to 1.
    private(set) var progress = 0.0

    /// An error to show in an alert.
    var errorMessage: String?

    /// Warnings from the last take or export.
    private(set) var warnings: [String] = []

    /// Set when something already running on the simulator (a Maestro driver) would make the
    /// take fail, so the view can ask before stopping it.
    var isAskingToStopLeftover = false

    /// What's already running, for that question.
    private(set) var leftoverProblem = ""

    private let document: DocumentViewModel
    private let playback: PlaybackViewModel
    private let cliManager = CLIManager()
    private let simulatorManager = SimulatorManager()
    private let settings: SettingsViewModel

    // Simulator apps hidden for the take running, shown again when it ends.
    @ObservationIgnored private var hiddenApps: [NSRunningApplication] = []

    @ObservationIgnored private var run: CLIRun?

    init(document: DocumentViewModel, playback: PlaybackViewModel, settings: SettingsViewModel) {
        self.document = document
        self.playback = playback
        self.settings = settings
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

    /// Makes the style the selected take's videos were rendered in the current style (saved to the
    /// Adept file, like any style change), so the editor matches what's playing.
    func useSelectedTakeStyle() {
        guard let take = self.takes.first(where: { take in
            return take.id == self.selectedTakeID
        }), let exported = take.exportedSettings else {
            return
        }

        self.document.use(style: exported.style)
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
            case "building":
                return "Building the tests…"

            case "recording":
                return "Starting the recording…"

            case "running":
                if self.document.file?.settings.runner == .manual {
                    return "Recording. Use the Simulator, then click Stop."
                }

                return "Running \(self.document.file?.targetName ?? "the test")…"

            case "stopping":
                return "Stopping the recording…"

            case "rendering":
                return "Rendering the touch overlay and combined video…"

            default:
                return "Taking…"
            }

        case .exporting:
            return "Rendering the touch overlay and combined video…"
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
            self.unreadableTakes = []
            self.selection = []
            return
        }

        do {
            let (takes, unreadable) = try await self.cliManager.takes(file: file.url)
            self.takes = takes
            self.unreadableTakes = unreadable
        } catch {
            self.takes = []
            self.unreadableTakes = []
            self.errorMessage = String(describing: error)
        }

        let stillThere = self.takes.contains { take in
            return take.id == self.selectedTakeID
        }

        if !stillThere {
            self.selection = []
        }
    }

    /// The chosen simulator, if it's still booted.
    var selectedDevice: SimulatorDevice? {
        return self.devices.first { device in
            return device.udid == self.selectedDeviceID
        }
    }

    // MARK: - Actions
    /// Starts a take on the chosen simulator. Something already running there (a Maestro driver)
    /// would make it fail, so that's asked about first.
    func startTake() async {
        guard let file = self.document.file, let device = self.selectedDevice, !self.isBusy else {
            return
        }

        if let problem = await self.simulatorManager.leftoverProblem(runner: file.runner, device: device) {
            self.leftoverProblem = problem
            self.isAskingToStopLeftover = true
            return
        }

        self.beginTake(stopRunningDriver: false)
    }

    /// The person agreed to stop what was already running.
    func startTakeStoppingLeftover() {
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

        self.perform(arguments: ["overlay", folder]) { [weak self] result in
            Task {
                await self?.refreshTakes()
                self?.playback.reload()
            }
        }
    }

    // MARK: - A take's menu
    /// Plays a take's combined video.
    func play(take: CLITake) {
        self.selection = [take.id]
    }

    /// Plays one of a take's videos.
    func play(take: CLITake, video: TakeVideo) {
        self.selection = [Self.selectionID(take: take, video: video)]
    }

    /// Exports a take (selecting it, so it's the one playing).
    func export(take: CLITake) {
        if self.selectedTakeID != take.id {
            self.selection = [take.id]
        }

        self.export()
    }

    /// The sidebar's selection for one of a take's videos: the video's path.
    static func selectionID(take: CLITake, video: TakeVideo) -> String {
        return self.url(take: take, video: video).path
    }

    static func url(take: CLITake, video: TakeVideo) -> URL {
        return URL(fileURLWithPath: take.folder).appendingPathComponent(video.fileName)
    }

    /// Whether a take's video has been written (the recording always has; the others once rendered).
    func exists(take: CLITake, video: TakeVideo) -> Bool {
        return FileManager.default.fileExists(atPath: Self.url(take: take, video: video).path)
    }

    func setExpanded(take: CLITake, expanded: Bool) {
        if expanded {
            self.expandedTakes.insert(take.id)
        } else {
            self.expandedTakes.remove(take.id)
        }
    }

    /// Shows the take's folder in the Finder.
    func showInFinder(take: CLITake) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: take.folder)])
    }

    /// Shows one of a take's videos in the Finder, selected.
    func showInFinder(take: CLITake, video: TakeVideo) {
        NSWorkspace.shared.activateFileViewerSelecting([Self.url(take: take, video: video)])
    }

    /// Opens one of a take's videos in its default app.
    func open(take: CLITake, video: TakeVideo) {
        NSWorkspace.shared.open(Self.url(take: take, video: video))
    }

    func copyPath(take: CLITake) {
        self.copy(text: take.folder)
    }

    func copyPath(take: CLITake, video: TakeVideo) {
        self.copy(text: Self.url(take: take, video: video).path)
    }

    private func copy(text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    // The sidebar's selection changed: work out the take and video, and play it.
    private func selectionChanged() {
        if self.selection.isEmpty {
            self.selectedTakeID = nil
            self.selectedVideo = .combined
            self.playback.load(folder: nil, video: .combined)
            return
        }

        // Several selected: they're for acting on together; what's playing stays.
        guard self.selection.count == 1, let selection = self.selection.first else {
            return
        }

        let isTake = self.takes.contains { take in
            return take.id == selection
        }

        if isTake {
            self.selectedTakeID = selection
            self.selectedVideo = .combined
        } else {
            let url = URL(fileURLWithPath: selection)
            self.selectedTakeID = url.deletingLastPathComponent().path
            self.selectedVideo = TakeVideo.allCases.first { video in
                return video.fileName == url.lastPathComponent
            } ?? .combined
        }

        self.playback.load(folder: self.selectedTakeID, video: self.selectedVideo)
    }

    func showInFinder(unreadable: CLIUnreadableTake) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: unreadable.folder)])
    }

    /// Moves a take that can't be read to the Trash.
    func delete(unreadable: CLIUnreadableTake) async {
        guard !self.isBusy else {
            return
        }

        do {
            _ = try await self.cliManager.result(arguments: ["delete", unreadable.folder])
        } catch {
            self.errorMessage = String(describing: error)
        }

        await self.refreshTakes()
    }

    /// The takes selected in the sidebar (a selected video counts as its take), newest first.
    var selectedTakes: [CLITake] {
        let folders = Set(self.selection.map { id in
            return self.takes.contains { take in
                return take.id == id
            } ? id : URL(fileURLWithPath: id).deletingLastPathComponent().path
        })

        return self.takes.filter { take in
            return folders.contains(take.id)
        }
    }

    /// What a take's Move to Trash acts on: every selected take when it's one of several
    /// selected, otherwise just it.
    func takesToDelete(from take: CLITake) -> [CLITake] {
        let selected = self.selectedTakes

        return selected.count > 1 && selected.contains(take) ? selected : [take]
    }

    /// Moves takes to the Trash (through the CLI, like every action).
    func delete(takes: [CLITake]) async {
        guard !self.isBusy, !takes.isEmpty else {
            return
        }

        // Playback holds the recording open, so let go of it first.
        if takes.contains(where: { take in
            return take.id == self.selectedTakeID
        }) {
            self.selection = []
        }

        do {
            _ = try await self.cliManager.result(arguments: ["delete"] + takes.map { take in
                return take.folder
            })
        } catch {
            self.errorMessage = String(describing: error)
        }

        self.selection = []
        await self.refreshTakes()
    }

    /// The Delete key: moves the selected takes to the Trash.
    func deleteSelectedTakes() async {
        await self.delete(takes: self.selectedTakes)
    }

    private func showHiddenApps() {
        self.simulatorManager.show(apps: self.hiddenApps)
        self.hiddenApps = []
    }

    private func beginTake(stopRunningDriver: Bool) {
        guard let file = self.document.file, let udid = self.selectedDeviceID else {
            return
        }

        self.document.saveNow()
        self.selection = []
        self.viewState = .taking(phase: "recording")
        self.output = []
        self.lastTakeFailed = false
        self.liveTouchIDs = []
        self.progress = 0
        self.warnings = []

        var arguments = ["take", file.url.path, "--device", udid]

        if stopRunningDriver {
            arguments.append("--stop-running-driver")
        }

        self.takeBegan?(file.settings.runner == .manual)

        // Automated takes can hide the Simulator (manual takes need it).
        if file.settings.runner != .manual && self.settings.hidesSimulatorDuringAutomatedTakes {
            self.hiddenApps = self.simulatorManager.hideSimulatorApps()
        }

        self.perform(arguments: arguments) { [weak self] result in
            self?.takeEnded?()
            self?.showHiddenApps()
            self?.lastTakeFailed = result?.passed == false

            Task {
                await self?.refreshTakes()

                if let folder = result?.take {
                    self?.selection = [folder]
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

        case "output":
            if let line = event.line {
                self.output.append(line)
            }

        case "touch":
            if let touch = event.touch, let id = event.touchID {
                self.liveTouchIDs.insert(id)
                self.touchArrived?(touch, id)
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
