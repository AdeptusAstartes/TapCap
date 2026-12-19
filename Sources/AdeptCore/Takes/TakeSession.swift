//
//  TakeSession.swift
//  Adept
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

    public var description: String {
        switch self {
        case .leftover(let problem):
            return problem

        case .wrongDevice(let name, let platform, let needed):
            return "\(name) is an \(platform.deviceKind), and this test only runs on an \(DevicePlatform.deviceKinds(of: needed))."

        case .stoppedWhileBuilding:
            return "Stopped while building, before recording started, so there's no take."
        }
    }
}

/// Records one take: starts the screen recording, runs the test, stops the recording, reads the
/// touches, lets the runner clean up, saves the take, and renders it.
public final class TakeSession: @unchecked Sendable {
    public let file: AdeptFile
    public let device: any Device
    public let runner: any TestRunner
    private let lock = NSLock()
    private var stopRequested = false
    private var testRun: (any TestRun)?
    private var building: Task<Void, Error>?
    private var recording: (any ScreenRecording)?
    private var report: (@Sendable (TakeEvent) -> Void)?

    /// Whether `stop()` was called.
    private var wasStopped: Bool {
        return self.lock.withLock {
            return self.stopRequested
        }
    }

    public init(file: AdeptFile, device: any Device) {
        self.file = file
        self.device = device
        self.runner = file.runner
    }

    /// Stops the take early, as Ctrl-C would. The recording stops at once (not after the test
    /// has shut down, which can take a second or two), and what was recorded is still saved and
    /// rendered.
    public func stop() {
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

    /// Runs the take. Check for (and stop) anything left running on the device first: with
    /// something there, this throws `TakeSessionError.leftover`.
    ///
    /// - Parameter renderer: renders the touch overlay and combined video at the end; nil skips that.
    public func run(renderer: TouchRenderer?, event: @escaping @Sendable (TakeEvent) -> Void) async throws -> Take {
        try self.runner.checkTarget()

        guard self.runner.platforms.contains(self.device.platform) else {
            throw TakeSessionError.wrongDevice(name: self.device.name, platform: self.device.platform, needed: self.runner.platforms)
        }

        if let problem = await self.runner.leftoverProblem(device: self.device) {
            throw TakeSessionError.leftover(problem)
        }

        let versions = try await self.checkVersions(event: event)

        // Built before recording, so the build isn't in the video.
        if self.runner.builds {
            try await self.build(event: event)
        }

        let scale = self.file.settings.scale > 0 ? self.file.settings.scale : try await self.device.display().scale
        let source = try await self.device.makeTouchSource(for: self.file.settings.runner)
        let folder = try Take.makeFolder(in: self.file.takesFolderURL, date: Date())
        let original = Take.videoFolder(take: folder, output: nil)
        try FileManager.default.createDirectory(at: original, withIntermediateDirectories: true)
        let recording = self.device.makeRecording(to: original.appendingPathComponent(TakeVideo.recording.fileName))
        self.keep(recording: recording, event: event)

        let overrodeStatusBar = await self.overrideStatusBar(event: event)
        let recordingStart: Date
        let passed: Bool?

        do {
            recordingStart = try await self.start(recording: recording, source: source, event: event)
        } catch {
            await self.restoreStatusBar(overridden: overrodeStatusBar)
            throw error
        }

        do {
            passed = try await self.runTest(source: source, recordingStart: recordingStart, scale: scale, event: event)
        } catch {
            source.stop()
            await recording.stop()
            await self.restoreStatusBar(overridden: overrodeStatusBar)
            await self.runner.cleanUp(device: self.device)
            throw error
        }

        // A stop asked for has already reported this.
        if !self.wasStopped {
            event(.phase(.stopping))
        }

        await recording.stop()
        await self.restoreStatusBar(overridden: overrodeStatusBar)
        let info = try await VideoInfo.load(url: recording.url)
        let reading = await source.finish(recordingStart: recordingStart, duration: info.duration, scale: scale)
        await self.runner.cleanUp(device: self.device)
        self.warn(about: reading, passed: passed, runner: versions.runner, event: event)

        let record = TakeRecord(adeptFile: self.file.url.path, runner: self.file.settings.runner, flow: self.file.targetURL?.path ?? "",
                                test: self.file.settings.test.isEmpty ? nil : self.file.settings.test, device: TakeDevice(device: self.device), scale: scale,
                                recordingStart: recordingStart, driverLog: reading.log?.path, touches: reading.touches, passed: passed,
                                runnerVersion: versions.runner.version, deviceToolVersion: versions.device.version, adeptVersion: AdeptVersion.current,
                                settings: self.file.settings)
        let take = Take(folder: folder, record: record)
        try take.save()

        if let renderer {
            event(.phase(.rendering))

            let exported = try await TakeExporter.export(take: take, settings: self.file.settings, renderer: renderer) { fraction in
                event(.progress(fraction))
            }

            for warning in exported.warnings {
                event(.warning(warning))
            }
        }

        event(.phase(.done))
        return take
    }

    // MARK: - Steps
    /// The versions of what runs the test and of the device's tool, with a warning for each that Adept
    /// hasn't been tested with. They can be one and the same (Xcode, for a UI test).
    private func checkVersions(event: (TakeEvent) -> Void) async throws -> (runner: ToolVersion, device: ToolVersion) {
        let runner = try await self.runner.toolVersion(device: self.device)
        let device = try await self.device.toolVersion()

        for tool in runner == device ? [runner] : [runner, device] {
            if let warning = tool.warning {
                event(.warning(warning))
            }
        }

        return (runner, device)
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

    /// Overrides the status bar for the take, if the Adept file asks for it. A device that can't is no reason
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

    /// Starts listening for touches, then recording, and returns the moment recording began.
    private func start(recording: any ScreenRecording, source: any TouchSource, event: (TakeEvent) -> Void) async throws -> Date {
        event(.phase(.recording))
        try await source.prepare()

        do {
            let recordingStart = try await recording.start()
            event(.recordingStarted(recordingStart))
            return recordingStart
        } catch {
            source.stop()
            throw error
        }
    }

    /// Runs the test to its end, reporting its touches as they're read. Returns whether it passed,
    /// or nil if the take was stopped.
    private func runTest(source: any TouchSource, recordingStart: Date, scale: Double,
                         event: @escaping @Sendable (TakeEvent) -> Void) async throws -> Bool? {
        let run = try self.runner.makeRun(device: self.device)

        if self.keep(run: run) {
            return nil
        }

        event(.phase(.running))

        try run.start { line in
            event(.output(line))
        }

        let watcher = Task {
            await source.watch(recordingStart: recordingStart, scale: scale) { id, touch in
                event(.touch(touch, id: id))
            }
        }

        let passed = await run.wait()
        watcher.cancel()
        await watcher.value
        return self.wasStopped ? nil : passed
    }

    /// Passes on what went wrong reading the touches. A test that ran to its end with no touches at
    /// all is suspicious too: a log Adept reads may have changed its wording.
    private func warn(about reading: TouchReading, passed: Bool?, runner: ToolVersion, event: (TakeEvent) -> Void) {
        for warning in reading.warnings {
            event(.warning(warning))
        }

        if let problem = reading.problem {
            event(.warning(problem))
        } else if reading.touches.isEmpty && passed != nil {
            event(.warning("No touches were found. Adept was tested with \(runner.title) \(runner.testedList); this is \(runner.version)."))
        }
    }

    // MARK: - Stopping
    /// Keeps the recording and the event reporter, so `stop()` can use them.
    private func keep(recording: any ScreenRecording, event: @escaping @Sendable (TakeEvent) -> Void) {
        self.lock.withLock {
            self.recording = recording
            self.report = event
        }
    }

    /// Keeps the build so `stop()` can cancel it; true if a stop was already asked for.
    private func keep(building: Task<Void, Error>) -> Bool {
        return self.lock.withLock {
            self.building = building
            return self.stopRequested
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
