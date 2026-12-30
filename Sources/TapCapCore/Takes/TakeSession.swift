//
//  TakeSession.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation

public enum TakeSessionError: Error, CustomStringConvertible {

    /// Something already running on the device would make the take fail; says what.
    case leftover(String)

    /// The runner's tests can't run on this device.
    case wrongDevice(name: String, platform: DevicePlatform, needed: [DevicePlatform])

    /// Stopped before recording began, so there's no take.
    case stoppedWhileBuilding

    /// Stopped while the test's tool was starting up, before recording began.
    case stoppedBeforeRecording

    /// The test ended before it said it had begun, so nothing was recorded.
    case testNeverBegan

    public var description: String {
        switch self {
        case .leftover(let problem):
            return problem

        case .wrongDevice(let name, let platform, let needed):
            return "\(name) is an \(platform.deviceKind), and this automation only runs on an \(DevicePlatform.deviceKinds(of: needed))."

        case .stoppedWhileBuilding:
            return "Stopped while building, before recording started, so there's no take."

        case .stoppedBeforeRecording:
            return "Stopped while the automation was starting up, before recording started, so there's no take."

        case .testNeverBegan:
            return "The automation ended before it began, so nothing was recorded. Its output says why. If it did run, the wording TapCap waits for may have changed."
        }
    }
}

/// Records one take: starts the screen recording, runs the test, stops the recording, reads the
/// touches, lets the runner clean up, saves the take, and renders it.
public final class TakeSession: @unchecked Sendable {
    public let file: TapCapFile
    public let device: any Device
    public let frameRate: Int
    public let runner: any TestRunner
    private let rendering = TakeRender()
    private let lock = NSLock()
    private var stopRequested = false
    private var testRun: (any TestRun)?
    private var building: Task<Void, Error>?
    private var recording: (any ScreenRecording)?
    private var report: (@Sendable (TakeEvent) -> Void)?

    /// How long an app takes to fade in over its launch screen, once it has something to show: 0.2 to 0.35 s on
    /// a simulator and an emulator, and a little more to be safe.
    static let openingFade = 0.4

    // What the test printed and what TapCap warned about, saved with the take.
    private var output: [String] = []
    private var warnings: [String] = []

    /// Whether `stop()` was called.
    private var wasStopped: Bool {
        return self.lock.withLock {
            return self.stopRequested
        }
    }

    /// - Parameter frameRate: what to render the take's videos at.
    public init(file: TapCapFile, device: any Device, frameRate: Int = 60) {
        self.file = file
        self.device = device
        self.frameRate = frameRate
        self.runner = file.runner
    }

    /// What Ctrl-C does: stops the recording or, once the take is being rendered, the rendering.
    public func interrupt() {
        if self.rendering.hasBegun {
            self.rendering.stop()
        } else {
            self.stop()
        }
    }

    /// Stops recording early. Does nothing once the take is being rendered. The recording stops at once (not after the test
    /// has shut down, which can take a second or two), and what was recorded is still saved and
    /// rendered.
    public func stop() {
        if self.rendering.hasBegun {
            return
        }

        self.lock.lock()
        let first = !self.stopRequested
        self.stopRequested = true
        let run = self.testRun
        let building = self.building
        let recording = self.recording
        let report = self.report
        self.lock.unlock()

        guard first else {
            return
        }

        building?.cancel()
        recording?.interrupt()
        run?.interrupt()
        report?(.phase(.stopping))
    }

    /// Holds a preview's test before its next step, if its runner can, until `resume`. A touch being made is finished,
    /// and the device goes on.
    public func pause() {
        if self.runner.canPause {
            self.currentRun()?.pause()
        }
    }

    public func resume() {
        self.currentRun()?.resume()
    }

    /// Runs the take. Check for (and stop) anything left running on the device first: with
    /// something there, this throws `TakeSessionError.leftover`.
    ///
    /// - Parameter renderer: renders the touch overlay and combined video at the end; nil skips that.
    /// - Returns: the take, not rendered (`isExported`) if that was stopped.
    public func run(renderer: TouchRenderer?, event report: @escaping @Sendable (TakeEvent) -> Void) async throws -> Take {
        // Every event passes through here, so the take can keep its output and warnings.
        let event: @Sendable (TakeEvent) -> Void = { [self] taken in
            self.keep(saved: taken)
            report(taken)
        }

        self.reportPreparing(event: event)
        try await self.check()
        async let runnerTool = self.runnerTool()
        let deviceTool = try await self.device.toolVersion()

        // Built before recording, so the build isn't in the video.
        if self.runner.builds {
            try await self.build(event: event)
        }

        let scale = try await self.scale()
        let source = try await self.device.makeTouchSource(for: self.file.settings.runner)
        let folder = try Take.makeFolder(in: self.file.takesFolderURL, date: Date())
        let original = Take.videoFolder(take: folder, output: nil)
        try FileManager.default.createDirectory(at: original, withIntermediateDirectories: true)
        let recording = self.device.makeRecording(to: original.appendingPathComponent(TakeVideo.recording.fileName))
        self.keep(event: event)

        // Read now, as the flow is when it runs.
        let beat = Beat.load(file: self.file)

        let overrodeStatusBar = await self.overrideStatusBar(event: event)
        var recordingStart: Date
        let passed: Bool?

        do {
            (recordingStart, passed) = try await self.record(recording: recording, source: source, scale: scale, event: event)
        } catch {
            source.stop()
            let wasRecording = self.hasStarted(recording: recording)

            if wasRecording {
                await recording.stop()
            }

            await self.restoreStatusBar(overridden: overrodeStatusBar)
            await self.runner.cleanUp(device: self.device)

            // Nothing was recorded, so there's no take: its folders, made for it, are empty.
            if !wasRecording {
                try? FileManager.default.removeItem(at: original)
                try? FileManager.default.removeItem(at: folder)
            }

            throw error
        }

        // A stop asked for has already reported this.
        if !self.wasStopped {
            event(.phase(.stopping))
        }

        await recording.stop()
        await self.restoreStatusBar(overridden: overrodeStatusBar)
        var info = try await VideoInfo.load(url: recording.url)
        var reading = await source.finish(recordingStart: recordingStart, duration: info.duration, scale: scale)
        await self.runner.cleanUp(device: self.device)
        await self.warn(about: reading, passed: passed, runner: runnerTool, event: event)

        // From here on, the take is as if recording had begun when the app opened.
        if let opening = await self.opening(recordingStart: recordingStart, duration: info.duration, touches: reading.touches) {
            do {
                let cut = try await RecordingStart.cut(seconds: opening, from: recording.url)
                recordingStart.addTimeInterval(cut)
                info = try await VideoInfo.load(url: recording.url)

                for index in reading.touches.indices {
                    reading.touches[index].start -= cut
                }
            } catch {
                event(.warning("Couldn't leave the app opening out of the video, so it's still there: \(error)"))
            }
        }

        let record = TakeRecord(tapCapFile: self.file.url.path, runner: self.file.settings.runner, flow: self.file.targetURL?.path ?? "",
                                test: self.file.settings.test.isEmpty ? nil : self.file.settings.test, device: TakeDevice(device: self.device), scale: scale,
                                recordingStart: recordingStart, duration: info.duration, driverLog: reading.log?.path, touches: reading.touches, beat: beat, passed: passed,
                                runnerVersion: await runnerTool.version, deviceToolVersion: deviceTool.version, tapCapVersion: TapCapVersion.current,
                                settings: self.file.settings)
        var take = Take(folder: folder, record: record)
        try self.saveOutput(take: take)
        take.record.warnings = self.savedWarnings
        try take.save()

        if let renderer {
            event(.phase(.rendering))

            // Nil if it was stopped: the take is kept, without its videos.
            let exported = try await self.rendering.run(take: take, settings: self.file.settings, frameRate: self.frameRate, renderer: renderer) { fraction in
                event(.progress(fraction))
            }

            for warning in exported?.warnings ?? [] {
                event(.warning(warning))
            }
        }

        event(.phase(.done))
        return take
    }

    /// Runs the test and reports its touches as they're read, as a take does, but records nothing and leaves no
    /// files. Check for anything left running on the device first, as for `run`.
    ///
    /// - Returns: whether the test passed, or nil if it was stopped.
    public func preview(event: @escaping @Sendable (TakeEvent) -> Void) async throws -> Bool? {
        self.keep(event: event)
        self.reportPreparing(event: event)
        try await self.check()
        async let runnerTool = self.runnerTool()

        do {
            if self.runner.builds {
                try await self.build(event: event)
            }

            let scale = try await self.scale()
            let source = try await self.device.makeTouchSource(for: self.file.settings.runner)
            let overrodeStatusBar = await self.overrideStatusBar(event: event)
            let start: Date
            let passed: Bool?

            do {
                (start, passed) = try await self.record(recording: NoRecording(), source: source, scale: scale, event: event)
            } catch {
                source.stop()
                await self.restoreStatusBar(overridden: overrodeStatusBar)
                await self.runner.cleanUp(device: self.device)
                throw error
            }

            // A stop asked for has already reported this.
            if !self.wasStopped {
                event(.phase(.stopping))
            }

            // Only for its warnings: the touches have been reported.
            let reading = await source.finish(recordingStart: start, duration: Date().timeIntervalSince(start), scale: scale)
            await self.restoreStatusBar(overridden: overrodeStatusBar)
            await self.runner.cleanUp(device: self.device)
            await self.warn(about: reading, passed: passed, runner: runnerTool, event: event)
            event(.phase(.done))
            return passed
        } catch TakeSessionError.stoppedWhileBuilding, TakeSessionError.stoppedBeforeRecording {
            // There was no take to lose, so stopping early is no error.
            return nil
        }
    }

    // MARK: - Steps
    /// Checks that the test exists and can run on the device, with nothing left running that would make it fail.
    private func check() async throws {
        try self.runner.checkTarget()
        let platforms = self.file.settings.runner.platforms

        guard platforms.contains(self.device.platform) else {
            throw TakeSessionError.wrongDevice(name: self.device.name, platform: self.device.platform, needed: platforms)
        }

        if let problem = await self.runner.leftoverProblem(device: self.device) {
            throw TakeSessionError.leftover(problem)
        }
    }

    /// What runs the test, and its version. Maestro takes a second to say, so it's asked while the test starts up.
    /// No answer is no reason to lose a take that's been recorded by then.
    private func runnerTool() async -> ToolVersion {
        return (try? await self.runner.toolVersion(device: self.device)) ?? ToolVersion(title: "the tool that runs it", version: "unknown")
    }

    /// Video pixels per screen point: what the TapCap file says, or else the device's own.
    private func scale() async throws -> Double {
        if self.file.settings.scale > 0 {
            return self.file.settings.scale
        }

        return try await self.device.display().scale
    }

    /// Builds the test, in a task `stop()` can cancel.
    private func build(event: @escaping @Sendable (TakeEvent) -> Void) async throws {
        event(.phase(.building))
        let runner = self.runner
        let device = self.device

        let build = Task {
            try await runner.build(device: device) { line in
                event(.output(line))
            }
        }

        if self.keep(building: build) {
            build.cancel()
        }

        do {
            try await build.value
        } catch is CancellationError {
            throw TakeSessionError.stoppedWhileBuilding
        }

        if self.wasStopped {
            throw TakeSessionError.stoppedWhileBuilding
        }
    }

    /// Overrides the status bar for the take, if the TapCap file asks for it. A device that can't is no reason
    /// to stop: the take goes on with a warning. Returns whether anything was changed, to put back.
    private func overrideStatusBar(event: (TakeEvent) -> Void) async -> Bool {
        guard self.file.settings.overrideStatusBar else {
            return false
        }

        do {
            return try await self.device.overrideStatusBar()
        } catch {
            event(.warning("Couldn't override the status bar, so the take shows it as it is: \(error)"))
            return false
        }
    }

    private func restoreStatusBar(overridden: Bool) async {
        if overridden {
            await self.device.restoreStatusBar()
        }
    }

    /// Says so at once if something is started before the test's tool, so that's never said to be starting first.
    private func reportPreparing(event: @Sendable (TakeEvent) -> Void) {
        if self.runner.prepares(device: self.device) {
            event(.phase(.preparing))
        }
    }

    /// Records the test: starts listening for touches, then the recording and the test, and runs the test to
    /// its end, reporting its touches as they're read. A test that says when it begins (`announcesTest`) is
    /// started first, and recorded from that moment, so its tool's start-up (seconds of an unchanging
    /// screen) isn't in the video. Any other is recorded from before it starts. Returns the moment recording
    /// began, and whether the test passed, or nil if the take was stopped.
    private func record(recording: any ScreenRecording, source: any TouchSource, scale: Double,
                        event: @escaping @Sendable (TakeEvent) -> Void) async throws -> (Date, Bool?) {
        try await source.prepare()
        let run = try await self.runner.makeRun(device: self.device)

        if self.keep(run: run) {
            throw TakeSessionError.stoppedBeforeRecording
        }

        let recordingStart: Date
        let ended: Task<Bool, Never>

        if run.announcesTest {
            let (began, signal) = AsyncStream<Void>.makeStream()
            event(.phase(.starting))

            try run.start { line in
                if run.saysTestBegan(line: line) {
                    signal.yield()
                }

                event(.output(line))
            }

            ended = Task {
                let passed = await run.wait()
                signal.finish()
                return passed
            }

            // The test begins, or ends (or is stopped) without beginning.
            var iterator = began.makeAsyncIterator()
            let hasBegun = await iterator.next() != nil

            if self.wasStopped {
                _ = await ended.value
                throw TakeSessionError.stoppedBeforeRecording
            }

            guard hasBegun else {
                _ = await ended.value
                throw TakeSessionError.testNeverBegan
            }

            do {
                recordingStart = try await self.start(recording: recording, event: event)
            } catch {
                // The test is already running; without a recording it has to stop too.
                run.interrupt()
                _ = await ended.value
                throw error
            }

            event(.phase(.running))
        } else {
            recordingStart = try await self.start(recording: recording, event: event)
            event(.phase(.running))

            try run.start { line in
                event(.output(line))
            }

            ended = Task {
                return await run.wait()
            }
        }

        let watcher = Task {
            await source.watch(recordingStart: recordingStart, scale: scale) { id, touch in
                event(.touch(touch, id: id))
            }
        }

        let passed = await ended.value
        watcher.cancel()
        await watcher.value
        return (recordingStart, self.wasStopped ? nil : passed)
    }

    /// How many seconds of the recording go by before the app the test opens is on screen, if they're to be left
    /// out. They aren't for a take by hand, where the person chose what to record.
    private func opening(recordingStart: Date, duration: Double, touches: [Touch]) async -> Double? {
        guard self.file.settings.startWhenAppIsOpen, self.file.settings.runner != .manual,
              let opened = await self.device.appOpened(after: recordingStart) else {
            return nil
        }

        return Self.opening(appOpened: opened.timeIntervalSince(recordingStart), firstTouch: touches.map(\.start).min(), duration: duration)
    }

    /// How much to leave out, in seconds: until the app has faded in, or until the first touch if that's sooner.
    /// Nil if anything was touched before the app opened, which makes its opening part of what the test shows, or if
    /// nothing would be left of the recording.
    static func opening(appOpened: Double, firstTouch: Double?, duration: Double) -> Double? {
        let faded = appOpened + Self.openingFade

        guard let firstTouch else {
            return faded < duration ? faded : nil
        }

        return appOpened < firstTouch ? min(faded, firstTouch) : nil
    }

    /// Starts recording, and returns the moment it began.
    private func start(recording: any ScreenRecording, event: (TakeEvent) -> Void) async throws -> Date {
        event(.phase(.recording))

        if self.keep(recording: recording) {
            throw TakeSessionError.stoppedBeforeRecording
        }

        let recordingStart = try await recording.start()
        event(.recordingStarted(recordingStart))
        return recordingStart
    }

    /// Passes on what went wrong reading the touches. A test that ran to its end with no touches at
    /// all is suspicious too: a log TapCap reads may have changed its wording.
    private func warn(about reading: TouchReading, passed: Bool?, runner: ToolVersion, event: (TakeEvent) -> Void) {
        for warning in reading.warnings {
            event(.warning(warning))
        }

        if let problem = reading.problem {
            event(.warning(problem))
        } else if reading.touches.isEmpty && passed != nil {
            event(.warning("No touches were found. If the automation did touch the screen, an update to \(runner.title) may have changed what TapCap reads. Check for a new version of TapCap."))
        }
    }

    // MARK: - Saving
    /// Keeps the test's output lines and TapCap's warnings, to save with the take.
    private func keep(saved event: TakeEvent) {
        self.lock.withLock {
            switch event {
            case .output(let line):
                self.output.append(line)

            case .warning(let message):
                self.warnings.append(message)

            default:
                break
            }
        }
    }

    private var savedWarnings: [String] {
        return self.lock.withLock {
            return self.warnings
        }
    }

    /// Writes the test's output into the take's folder, one line after another, as it was printed.
    private func saveOutput(take: Take) throws {
        let lines = self.lock.withLock {
            return self.output
        }

        let text = lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
        try text.write(to: take.folder.appendingPathComponent(Take.outputFileName), atomically: true, encoding: .utf8)
    }

    // MARK: - Stopping
    /// Keeps the event reporter, so `stop()` can use it.
    private func keep(event: @escaping @Sendable (TakeEvent) -> Void) {
        self.lock.withLock {
            self.report = event
        }
    }

    /// Keeps the recording, just before it starts, so `stop()` can stop it; true if a stop was already asked
    /// for, and it mustn't start.
    private func keep(recording: any ScreenRecording) -> Bool {
        return self.lock.withLock {
            self.recording = recording
            return self.stopRequested
        }
    }

    /// Whether the recording was started (it's kept just before it starts).
    private func hasStarted(recording: any ScreenRecording) -> Bool {
        return self.lock.withLock {
            return self.recording != nil
        }
    }

    /// Keeps the build so `stop()` can cancel it; true if a stop was already asked for.
    private func keep(building: Task<Void, Error>) -> Bool {
        return self.lock.withLock {
            self.building = building
            return self.stopRequested
        }
    }

    private func currentRun() -> (any TestRun)? {
        return self.lock.withLock {
            return self.testRun
        }
    }

    /// Keeps the run so `stop()` can interrupt it; true if a stop was already asked for.
    private func keep(run: any TestRun) -> Bool {
        return self.lock.withLock {
            self.testRun = run
            return self.stopRequested
        }
    }
}

/// Stands in for the recording in a preview, which has none: only the moment it began, for the touches' times.
private struct NoRecording: ScreenRecording {
    let url = URL(filePath: "/dev/null")

    func start() async throws -> Date {
        return Date()
    }

    func interrupt() {
    }

    func stop() async {
    }
}
