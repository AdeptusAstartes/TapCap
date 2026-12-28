//
//  RecordingViewModel.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import AppKit
import Foundation

/// Records takes, and renders finished ones again. Both run the bundled `tapcap` command, one at a
/// time, so the app does exactly what the CLI does.
@MainActor
@Observable
final class RecordingViewModel {

    enum ViewState: Equatable {
        case idle

        // A take is running.
        case taking(phase: TakePhase)

        // A finished take is being rendered again.
        case rendering
    }

    private(set) var viewState: ViewState = .idle

    /// The test's output: live during a take, otherwise the selected take's, as saved with it.
    private(set) var output: [String] = []

    /// Whether the last take's flow or test failed (not passed, and not stopped).
    private(set) var lastTakeFailed = false

    /// Rendering progress, 0 to 1.
    private(set) var progress = 0.0

    /// Whether the render has been told to stop, and hasn't yet.
    private(set) var isStoppingRender = false

    /// Warnings from the current or last take or render.
    private(set) var warnings: [String] = []

    /// An error to show in an alert.
    var errorMessage: String?

    /// Set when something already running on the simulator (a Maestro driver) would make the
    /// take fail, so the view can ask before stopping it.
    var isAskingToStopLeftover = false

    /// What's already running, for that question.
    private(set) var leftoverProblem = ""

    /// Called as a take starts (with what runs it), when its recording starts (with
    /// the moment), with each touch as it's read, and when it's over (with its folder, if there is
    /// a take).
    @ObservationIgnored var takeBegan: ((RunnerKind) -> Void)?
    @ObservationIgnored var recordingStarted: ((Date) -> Void)?
    @ObservationIgnored var touchArrived: ((Touch, Int) -> Void)?
    @ObservationIgnored var takeEnded: ((URL?) -> Void)?

    /// Called when a render starts, and when it's over.
    @ObservationIgnored var renderBegan: (() -> Void)?
    @ObservationIgnored var renderEnded: (() -> Void)?

    // The touches read during the current take, by ID: a touch is sent again as more of it is read.
    private var liveTouchIDs: Set<Int> = []

    private let document: DocumentViewModel
    private let devices: DevicesViewModel
    private let settings: SettingsViewModel
    private let cliManager = CLIManager()
    private let simulatorManager = SimulatorManager()

    // The command running, to stop it.
    @ObservationIgnored private var run: CLIRun?

    // Simulator apps hidden for the take running, shown again when it ends.
    @ObservationIgnored private var hiddenApps: [NSRunningApplication] = []

    var isBusy: Bool {
        return self.viewState != .idle
    }

    var canTake: Bool {
        return self.document.file != nil && self.devices.selectedID != nil && !self.isBusy
    }

    /// Whether the recording can be stopped: not once the take is stopping or rendering.
    var canStop: Bool {
        return self.viewState == .taking(phase: .recording) || self.viewState == .taking(phase: .running)
    }

    /// Whether videos are being rendered, so there's progress to show.
    var isRendering: Bool {
        return self.viewState == .rendering || self.viewState == .taking(phase: .rendering)
    }

    /// Whether the rendering can be stopped.
    var canStopRender: Bool {
        return self.isRendering && !self.isStoppingRender
    }

    /// How many touches have been read during the current take.
    var liveTouches: Int {
        return self.liveTouchIDs.count
    }

    /// Whether touches are read while the take runs. An Android test's are only known once it's over.
    var countsLiveTouches: Bool {
        return self.document.file?.settings.runner != .instrumented
    }

    /// What's happening, for the status line.
    var statusText: String {
        if self.isStoppingRender {
            return String(localized: .recordStatusStoppingRender)
        }

        switch self.viewState {
        case .idle:
            return ""

        case .taking(.building):
            return String(localized: .recordStatusBuilding)

        case .taking(.recording):
            return String(localized: .recordStatusStarting)

        case .taking(.running):
            if self.isManual {
                return String(localized: .recordStatusRecordingByHand(device: self.devices.selected?.name ?? String(localized: .commonTheDevice)))
            }

            return String(localized: .recordStatusRunning(test: self.document.file?.targetName ?? String(localized: .commonTheTest)))

        case .taking(.stopping):
            return String(localized: .recordStatusStopping)

        case .taking(.rendering), .taking(.done), .rendering:
            return String(localized: .recordStatusRendering)
        }
    }

    /// The warnings on one line, for the status line, or nil if there are none. The output drawer has
    /// them in full.
    var warningSummary: String? {
        if self.warnings.count > 1 {
            return String(localized: .recordStatusWarnings(count: self.warnings.count))
        }

        return self.warnings.first
    }

    /// Whether the open file's touches are made by hand.
    private var isManual: Bool {
        return self.document.file?.settings.runner == .manual
    }

    init(document: DocumentViewModel, devices: DevicesViewModel, settings: SettingsViewModel) {
        self.document = document
        self.devices = devices
        self.settings = settings
    }


    // MARK: - Taking
    /// Starts a take on the chosen simulator. Something already running there (a Maestro driver)
    /// would make it fail, so that's asked about first.
    func startTake() async {
        guard let file = self.document.file, let device = self.devices.selected, !self.isBusy else {
            return
        }

        if let problem = await self.simulatorManager.leftoverProblem(runner: file.runner, device: device) {
            self.leftoverProblem = problem
            self.isAskingToStopLeftover = true
            return
        }

        self.beginTake(stoppingLeftover: false)
    }

    /// The person agreed to stop what was already running.
    func startTakeStoppingLeftover() {
        self.beginTake(stoppingLeftover: true)
    }

    /// Stops the rendering. Only its own button does, never ⌘., which someone may press twice to stop recording. A new take is kept, not rendered; one being rendered again keeps the videos it had.
    func stopRender() {
        guard self.canStopRender else {
            return
        }

        self.isStoppingRender = true
        self.run?.interrupt()
    }

    /// Stops the take early, as Ctrl-C would. What was recorded is kept and rendered.
    func stopTake() {
        guard self.canStop else {
            return
        }

        // Shown at once: the CLI's own report takes a moment to arrive.
        self.viewState = .taking(phase: .stopping)
        self.run?.interrupt()
    }

    private func beginTake(stoppingLeftover: Bool) {
        guard let file = self.document.file, let udid = self.devices.selectedID, !self.isBusy else {
            return
        }

        guard let run = self.start(state: .taking(phase: .recording), command: {
            return try self.cliManager.take(file: file.url, udid: udid, stoppingLeftover: stoppingLeftover)
        }) else {
            return
        }

        self.show(takeRunning: run, runner: file.settings.runner)
    }

    /// Follows a take that has started, by the app or by an AI agent, to its end.
    private func show(takeRunning run: CLIRun, runner: RunnerKind) {
        self.output = []
        self.lastTakeFailed = false
        self.liveTouchIDs = []
        self.takeBegan?(runner)

        // Automated takes can hide the Simulator (manual takes need it, and Android ones don't use it).
        if !self.isManual && self.devices.selected?.platform == .iOS && self.settings.hidesSimulatorDuringAutomatedTakes {
            self.hiddenApps = self.simulatorManager.hideSimulatorApps()
        }

        Task {
            let folder = await self.follow(run: run)
            self.simulatorManager.show(apps: self.hiddenApps)
            self.hiddenApps = []
            self.takeEnded?(folder)
        }
    }

    /// Shows what a take's test printed, and what TapCap warned about, as saved with it; nil clears the
    /// drawer. Ignored while a take or render is running: the drawer shows that one live.
    func show(take: TakeSummary?) {
        guard !self.isBusy else {
            return
        }

        self.output = take?.savedOutput() ?? []
        self.warnings = take?.warnings ?? []
        self.lastTakeFailed = take?.passed == false
    }

    // MARK: - Rendering
    /// Renders a take again in the current style.
    func render(take folder: String) {
        guard !self.isBusy, let run = self.start(state: .rendering, command: {
            return try self.cliManager.render(take: folder, file: self.document.file?.url)
        }) else {
            return
        }

        self.show(renderRunning: run)
    }

    /// Follows a render that has started, by the app or by an AI agent, to its end.
    private func show(renderRunning run: CLIRun) {
        self.renderBegan?()

        Task {
            await self.follow(run: run)
            self.renderEnded?()
        }
    }

    // MARK: - AI agents
    /// Shows a take or render an AI agent has started, as if it had been started here. Its project has to be open.
    func show(agentWork work: AgentWork) {
        guard !self.isBusy, let file = self.document.file else {
            return
        }

        self.progress = 0
        self.warnings = []
        let run = self.cliManager.follow(work: work)
        self.run = run

        switch work.kind {
        case .take:
            self.viewState = .taking(phase: .recording)
            self.show(takeRunning: run, runner: file.settings.runner)

        case .render:
            self.viewState = .rendering
            self.show(renderRunning: run)
        }
    }

    // MARK: - Running the command
    /// Starts a command, with the TapCap file it reads saved first. Nil (with an error showing) if it
    /// couldn't start.
    private func start(state: ViewState, command: () throws -> CLIRun) -> CLIRun? {
        self.document.saveNow()
        self.progress = 0
        self.warnings = []

        do {
            let run = try command()
            self.run = run
            self.viewState = state
            return run
        } catch {
            self.errorMessage = String(describing: error)
            return nil
        }
    }

    /// Follows a command to its end. Returns the take it recorded, if it recorded one.
    @discardableResult
    private func follow(run: CLIRun) async -> URL? {
        var folder: URL?

        for await event in run.events {
            if case .recorded(let recorded, let passed) = event {
                folder = recorded
                self.lastTakeFailed = passed == false
            }

            self.handle(event: event)
        }

        self.run = nil
        self.isStoppingRender = false
        self.viewState = .idle
        return folder
    }

    private func handle(event: CommandEvent) {
        switch event {
        case .phase(let phase):
            self.show(phase: phase)

        case .recordingStarted(let time):
            self.recordingStarted?(time)

        case .output(let line):
            self.output.append(line)

        case .touch(let touch, let id):
            self.liveTouchIDs.insert(id)
            self.touchArrived?(touch, id)

        case .progress(let progress):
            self.progress = progress

        case .warning(let message):
            self.warnings.append(message)

        case .error(let message):
            self.errorMessage = message

        default:
            break
        }
    }

    /// Once the take is stopping, a late report of an earlier phase doesn't take it back.
    private func show(phase: TakePhase) {
        let isEnding = self.viewState == .taking(phase: .stopping) || self.viewState == .taking(phase: .rendering)

        if isEnding && (phase == .recording || phase == .running) {
            return
        }

        self.viewState = .taking(phase: phase)
    }
}
