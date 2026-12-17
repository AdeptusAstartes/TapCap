//
//  TakeSession.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

public enum AdeptVersion {
    public static let current = "0.1.0"

    /// The Xcode versions Adept has been tested with. Others get a warning but still run.
    public static let testedXcodeVersions = ["27.2"]

    /// "27.2" from `xcodebuild -version`.
    public static func xcode() async -> String {
        guard let output = try? await Shell.run(executable: "/usr/bin/xcodebuild", arguments: ["-version"]) else {
            return "unknown"
        }

        let first = output.split(whereSeparator: \.isNewline).first ?? ""
        return first.replacingOccurrences(of: "Xcode ", with: "").trimmingCharacters(in: .whitespaces)
    }
}

public enum TakePhase: String, Codable, Sendable {
    case building
    case recording
    case running
    case stopping
    case rendering
    case done
}

/// What a take reports while it runs.
public enum TakeEvent: Sendable {
    case phase(TakePhase)

    /// The wall-clock moment recording began: time 0 for the touches' `start`.
    case recordingStarted(Date)

    /// A line of the test's output.
    case output(String)

    /// A touch read during the take, in video time. A touch is reported again with the same ID
    /// as more of it is read (a swipe as it moves).
    case touch(Touch, id: Int)

    case warning(String)

    /// Rendering progress, 0 to 1.
    case progress(Double)
}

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
        let runner = self.runner
        try runner.checkTarget()

        if let problem = await runner.leftoverProblem(device: self.device) {
            throw TakeSessionError.leftover(problem)
        }

        let runnerVersion = try await runner.version()
        let xcodeVersion = await AdeptVersion.xcode()

        if !runner.testedVersions.contains(runnerVersion) {
            event(.warning("Adept hasn't been tested with \(runner.title) \(runnerVersion) (tested: \(runner.testedVersions.joined(separator: ", ")))."))
        }

        // A runner that is Xcode (XCUITest) has just been checked.
        if runner.title != "Xcode" && !AdeptVersion.testedXcodeVersions.contains(xcodeVersion) {
            event(.warning("Adept hasn't been tested with Xcode \(xcodeVersion) (tested: \(AdeptVersion.testedXcodeVersions.joined(separator: ", ")))."))
        }

        // Built before recording, so the build isn't in the video.
        if runner.builds {
            event(.phase(.building))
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

            if self.wasStopped() {
                throw TakeSessionError.stoppedWhileBuilding
            }
        }

        let scale = self.file.settings.scale > 0 ? self.file.settings.scale : try await Simulator.scale(of: self.device)
        let source = try await runner.makeTouchSource(device: self.device)
        let folder = try Take.makeFolder(in: self.file.takesFolderURL, date: Date())
        let recording = ScreenRecording(udid: self.device.udid, url: folder.appendingPathComponent("recording.mov"))
        self.keep(recording: recording, event: event)

        event(.phase(.recording))
        try await source.prepare()
        let recordingStart: Date

        do {
            recordingStart = try await recording.start()
        } catch {
            source.stop()
            throw error
        }

        event(.recordingStarted(recordingStart))
        var passed: Bool?

        do {
            let run = try runner.makeRun(device: self.device)
            let stopped = self.keep(run: run)

            if !stopped {
                event(.phase(.running))

                try run.start { line in
                    event(.output(line))
                }

                let watcher = Task {
                    await source.watch(recordingStart: recordingStart, scale: scale) { id, touch in
                        event(.touch(touch, id: id))
                    }
                }

                let testPassed = await run.wait()
                watcher.cancel()
                await watcher.value

                if !self.wasStopped() {
                    passed = testPassed
                }
            }
        } catch {
            source.stop()
            await recording.stop()
            await runner.cleanUp(device: self.device)
            throw error
        }

        // A stop asked for has already reported this.
        if !self.wasStopped() {
            event(.phase(.stopping))
        }

        await recording.stop()
        let info = try await VideoInfo.load(url: recording.url)
        let reading = await source.finish(recordingStart: recordingStart, duration: info.duration, scale: scale)
        await runner.cleanUp(device: self.device)

        for warning in reading.warnings {
            event(.warning(warning))
        }

        if let problem = reading.problem {
            event(.warning(problem))
        } else if reading.touches.isEmpty && passed != nil {
            event(.warning("No touches were found. Adept was tested with \(runner.title) \(runner.testedVersions.joined(separator: ", ")); this is \(runnerVersion)."))
        }

        let xcuitest = self.file.settings.runner == .xcuitest
        let flow: String

        switch self.file.settings.runner {
        case .maestro:
            flow = self.file.flowURL.path

        case .xcuitest:
            flow = self.file.projectURL.path

        case .manual:
            flow = ""
        }

        let record = TakeRecord(adeptFile: self.file.url.path, runner: self.file.settings.runner, flow: flow,
                                test: xcuitest ? self.file.settings.test : nil, device: self.device, scale: scale,
                                recordingStart: recordingStart, driverLog: reading.log?.path, touches: reading.touches, passed: passed,
                                maestroVersion: runnerVersion, xcodeVersion: xcodeVersion, adeptVersion: AdeptVersion.current,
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

    /// Keeps the recording and the event reporter, so `stop()` can use them.
    private func keep(recording: ScreenRecording, event: @escaping @Sendable (TakeEvent) -> Void) {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        self.recording = recording
        self.report = event
    }

    /// Keeps the build so `stop()` can cancel it; true if a stop was already asked for.
    private func keep(building: Task<Void, Error>) -> Bool {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        self.building = building
        return self.stopRequested
    }

    /// Keeps the run so `stop()` can interrupt it; true if a stop was already asked for.
    private func keep(run: any TestRun) -> Bool {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        self.testRun = run
        return self.stopRequested
    }

    private func wasStopped() -> Bool {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.stopRequested
    }
}
