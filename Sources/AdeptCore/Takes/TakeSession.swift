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

    /// Stopped before recording began, so there's no take.
    case stoppedWhileBuilding

    public var description: String {
        switch self {
        case .leftover(let problem):
            return problem

        case .stoppedWhileBuilding:
            return "Stopped while building, before recording started, so there's no take."
        }
    }
}

/// Records one take: starts the screen recording, runs the test, stops the recording, reads the
/// touches, lets the runner clean up, saves the take, and renders it.
public final class TakeSession: @unchecked Sendable {
    public let file: AdeptFile
    public let device: SimulatorDevice
    public let runner: any TestRunner
    private let lock = NSLock()
    private var stopRequested = false
    private var testRun: (any TestRun)?
    private var building: Task<Void, Error>?
    private var recording: ScreenRecording?
    private var report: (@Sendable (TakeEvent) -> Void)?

    /// Whether `stop()` was called.
    private var wasStopped: Bool {
        return self.lock.withLock {
            return self.stopRequested
        }
    }

    public init(file: AdeptFile, device: SimulatorDevice) {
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

        if let problem = await self.runner.leftoverProblem(device: self.device) {
            throw TakeSessionError.leftover(problem)
        }

        let versions = try await self.checkVersions(event: event)

        // Built before recording, so the build isn't in the video.
        if self.runner.builds {
            try await self.build(event: event)
        }

        let scale = self.file.settings.scale > 0 ? self.file.settings.scale : try await Simulator.scale(of: self.device)
        let source = try await self.runner.makeTouchSource(device: self.device)
        let folder = try Take.makeFolder(in: self.file.takesFolderURL, date: Date())
        let recording = ScreenRecording(udid: self.device.udid, url: folder.appendingPathComponent(TakeVideo.recording.fileName))
        self.keep(recording: recording, event: event)

        let recordingStart = try await self.start(recording: recording, source: source, event: event)
        let passed: Bool?

        do {
            passed = try await self.runTest(source: source, recordingStart: recordingStart, scale: scale, event: event)
        } catch {
            source.stop()
            await recording.stop()
            await self.runner.cleanUp(device: self.device)
            throw error
        }

        // A stop asked for has already reported this.
        if !self.wasStopped {
            event(.phase(.stopping))
        }

        await recording.stop()
        let info = try await VideoInfo.load(url: recording.url)
        let reading = await source.finish(recordingStart: recordingStart, duration: info.duration, scale: scale)
        await self.runner.cleanUp(device: self.device)
        self.warn(about: reading, passed: passed, runnerVersion: versions.runner, event: event)

        let record = TakeRecord(adeptFile: self.file.url.path, runner: self.file.settings.runner, flow: self.file.targetURL?.path ?? "",
                                test: self.file.settings.runner == .xcuitest ? self.file.settings.test : nil, device: self.device, scale: scale,
                                recordingStart: recordingStart, driverLog: reading.log?.path, touches: reading.touches, passed: passed,
                                maestroVersion: versions.runner, xcodeVersion: versions.xcode, adeptVersion: AdeptVersion.current,
                                settings: self.file.settings)
        let take = Take(folder: folder, record: record)
        try take.save()

        if let renderer {
            event(.phase(.rendering))

            try await TakeExporter.export(take: take, settings: self.file.settings, renderer: renderer) { fraction in
                event(.progress(fraction))
            }
        }

        event(.phase(.done))
        return take
    }

    // MARK: - Steps
    /// The runner's and Xcode's versions, with a warning for one Adept hasn't been tested with.
    private func checkVersions(event: (TakeEvent) -> Void) async throws -> (runner: String, xcode: String) {
        let runnerVersion = try await self.runner.version()
        let xcodeVersion = await AdeptVersion.xcode()

        if !self.runner.testedVersions.contains(runnerVersion) {
            event(.warning("Adept hasn't been tested with \(self.runner.title) \(runnerVersion) (tested: \(self.runner.testedVersions.joined(separator: ", ")))."))
        }

        // A runner that is Xcode (XCUITest) has just been checked.
        if self.runner.title != "Xcode" && !AdeptVersion.testedXcodeVersions.contains(xcodeVersion) {
            event(.warning("Adept hasn't been tested with Xcode \(xcodeVersion) (tested: \(AdeptVersion.testedXcodeVersions.joined(separator: ", ")))."))
        }

        return (runnerVersion, xcodeVersion)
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

    /// Starts listening for touches, then recording, and returns the moment recording began.
    private func start(recording: ScreenRecording, source: any TouchSource, event: (TakeEvent) -> Void) async throws -> Date {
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
    private func warn(about reading: TouchReading, passed: Bool?, runnerVersion: String, event: (TakeEvent) -> Void) {
        for warning in reading.warnings {
            event(.warning(warning))
        }

        if let problem = reading.problem {
            event(.warning(problem))
        } else if reading.touches.isEmpty && passed != nil {
            event(.warning("No touches were found. Adept was tested with \(self.runner.title) \(self.runner.testedVersions.joined(separator: ", ")); this is \(runnerVersion)."))
        }
    }

    // MARK: - Stopping
    /// Keeps the recording and the event reporter, so `stop()` can use them.
    private func keep(recording: ScreenRecording, event: @escaping @Sendable (TakeEvent) -> Void) {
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
