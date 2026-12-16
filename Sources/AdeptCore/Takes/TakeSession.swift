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

    /// A line of Maestro's output.
    case maestro(String)

    /// A touch read from the driver log during the take, in video time.
    case touch(Touch)

    case warning(String)

    /// Rendering progress, 0 to 1.
    case progress(Double)
}

public enum TakeSessionError: Error, CustomStringConvertible {
    case driverRunning(SimulatorDevice)

    public var description: String {
        switch self {
        case .driverRunning(let device):
            return "A Maestro driver is already running on \(device.name) (from Maestro Studio, the Maestro MCP or an earlier run). The take would fail with \"iOS driver not ready in time\" until it's stopped."
        }
    }
}

/// Records one take: starts the screen recording, runs the flow, stops the recording, stops the
/// Maestro driver it started, saves the take, and renders it.
public final class TakeSession: @unchecked Sendable {
    public let file: AdeptFile
    public let device: SimulatorDevice
    private let lock = NSLock()
    private var stopRequested = false
    private var maestroRun: MaestroRun?
    private var recording: ScreenRecording?
    private var report: (@Sendable (TakeEvent) -> Void)?

    public init(file: AdeptFile, device: SimulatorDevice) {
        self.file = file
        self.device = device
    }

    /// Stops the take early, as Ctrl-C would. The recording stops at once (not after Maestro
    /// has shut down, which takes a second or two), and what was recorded is still saved and
    /// rendered.
    public func stop() {
        self.lock.lock()
        let first = !self.stopRequested
        self.stopRequested = true
        let run = self.maestroRun
        let recording = self.recording
        let report = self.report
        self.lock.unlock()

        guard first else {
            return
        }

        recording?.interrupt()
        run?.interrupt()
        report?(.phase(.stopping))
    }

    /// Runs the take. Check for (and stop) a leftover Maestro driver first: with one running,
    /// this throws `TakeSessionError.driverRunning`.
    ///
    /// - Parameter renderer: renders the touch overlay and combined video at the end; nil skips that.
    public func run(renderer: TouchRenderer?, event: @escaping @Sendable (TakeEvent) -> Void) async throws -> Take {
        try self.file.checkFlow()

        if try await Maestro.driver(udid: self.device.udid) != nil {
            throw TakeSessionError.driverRunning(self.device)
        }

        let maestroVersion = try await Maestro.version()
        let xcodeVersion = await AdeptVersion.xcode()

        if !Maestro.testedVersions.contains(maestroVersion) {
            event(.warning("Adept hasn't been tested with Maestro \(maestroVersion) (tested: \(Maestro.testedVersions.joined(separator: ", ")))."))
        }

        if !AdeptVersion.testedXcodeVersions.contains(xcodeVersion) {
            event(.warning("Adept hasn't been tested with Xcode \(xcodeVersion) (tested: \(AdeptVersion.testedXcodeVersions.joined(separator: ", ")))."))
        }

        let scale = self.file.settings.scale > 0 ? self.file.settings.scale : try await Simulator.scale(of: self.device)
        let folder = try Take.makeFolder(in: self.file.takesFolderURL, date: Date())
        let recording = ScreenRecording(udid: self.device.udid, url: folder.appendingPathComponent("recording.mov"))
        self.keep(recording: recording, event: event)

        event(.phase(.recording))
        let recordingStart = try await recording.start()
        event(.recordingStarted(recordingStart))
        var passed: Bool?
        var driverLog: URL?

        do {
            let run = try Maestro.test(flow: self.file.flowURL, udid: self.device.udid)
            let stopped = self.keep(run: run)

            if !stopped {
                event(.phase(.running))

                try run.start { line in
                    event(.maestro(line))
                }

                let watcher = Task {
                    return await self.watchDriverLog(since: recordingStart, scale: scale, event: event)
                }

                let flowPassed = await run.wait()
                watcher.cancel()
                driverLog = await watcher.value

                if !self.wasStopped() {
                    passed = flowPassed
                }
            }
        } catch {
            await recording.stop()
            throw error
        }

        // A stop asked for has already reported this.
        if !self.wasStopped() {
            event(.phase(.stopping))
        }

        await recording.stop()

        // Stop the driver this take started, or the next take fails.
        if let driver = try? await Maestro.driver(udid: self.device.udid) {
            if driverLog == nil {
                driverLog = await Maestro.driverLog(of: driver)
            }

            await Maestro.stop(driver: driver)
        }

        if driverLog == nil {
            driverLog = Maestro.newestDriverLog(since: recordingStart)
        }

        let info = try await VideoInfo.load(url: recording.url)
        var touches: [Touch] = []

        if let driverLog {
            let events = (try? DriverLog.events(at: driverLog)) ?? []
            touches = Touch.touches(from: events, recordingStart: recordingStart, duration: info.duration, scale: scale)
        } else {
            event(.warning("Couldn't find Maestro's driver log (xctest_runner_*.log), so there are no touches to draw."))
        }

        if driverLog != nil && touches.isEmpty && passed != nil {
            event(.warning("No touches were found in Maestro's driver log. Adept was tested with Maestro \(Maestro.testedVersions.joined(separator: ", ")); this is \(maestroVersion)."))
        }

        let record = TakeRecord(adeptFile: self.file.url.path, flow: self.file.flowURL.path, device: self.device, scale: scale,
                                recordingStart: recordingStart, driverLog: driverLog?.path, touches: touches, passed: passed,
                                maestroVersion: maestroVersion, xcodeVersion: xcodeVersion, adeptVersion: AdeptVersion.current,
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

    /// Keeps the run so `stop()` can interrupt it; true if a stop was already asked for.
    private func keep(run: MaestroRun) -> Bool {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        self.maestroRun = run
        return self.stopRequested
    }

    private func wasStopped() -> Bool {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.stopRequested
    }

    /// Finds the driver log while the flow runs and reports each new touch as soon as it's
    /// written, for the live view. Returns the log, if it was found.
    ///
    /// The log is found once (asking the OS which file the driver writes to), then only what's
    /// added to it is read, every 50 ms, so the delay doesn't grow with the log.
    private func watchDriverLog(since start: Date, scale: Double, event: @Sendable (TakeEvent) -> Void) async -> URL? {
        var log: URL?

        while !Task.isCancelled && log == nil {
            if let driver = try? await Maestro.driver(udid: self.device.udid) {
                log = await Maestro.driverLog(of: driver)
            }

            if log == nil {
                try? await Task.sleep(for: .milliseconds(200))
            }
        }

        guard let log, let tail = LogTail(url: log) else {
            return log
        }

        while !Task.isCancelled {
            let text = tail.newLines()

            if !text.isEmpty {
                let events = DriverLog.events(in: text)

                for touch in Touch.touches(from: events, recordingStart: start, duration: .greatestFiniteMagnitude, scale: scale) {
                    event(.touch(touch))
                }
            }

            try? await Task.sleep(for: .milliseconds(50))
        }

        return log
    }
}

/// Reads what's been added to a growing file, whole lines at a time.
final class LogTail {
    private let handle: FileHandle

    // The end of the last read, when it stopped partway through a line.
    private var partial = Data()

    init?(url: URL) {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return nil
        }

        self.handle = handle
    }

    deinit {
        try? self.handle.close()
    }

    /// The complete lines added since the last call (all of the file, the first time).
    func newLines() -> String {
        guard let data = try? self.handle.readToEnd(), !data.isEmpty else {
            return ""
        }

        self.partial.append(data)

        guard let lastNewline = self.partial.lastIndex(of: 10) else {
            return ""
        }

        let complete = self.partial[self.partial.startIndex...lastNewline]
        let text = String(decoding: complete, as: UTF8.self)
        self.partial.removeSubrange(self.partial.startIndex...lastNewline)
        return text
    }
}
