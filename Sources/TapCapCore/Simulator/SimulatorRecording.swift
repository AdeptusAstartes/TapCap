//
//  SimulatorRecording.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// A screen recording of a simulator, made with `simctl io recordVideo`.
public final class SimulatorRecording: ScreenRecording, @unchecked Sendable {
    public let url: URL
    private let process: StreamingProcess
    private let lock = NSLock()
    private var startTime: Date?
    private var output: [String] = []
    private var interrupted = false

    public init(udid: String, url: URL) {
        self.url = url
        self.process = StreamingProcess(executable: "/usr/bin/xcrun", arguments: ["simctl", "io", udid, "recordVideo", "--codec", "h264", "--force", url.path])
    }

    /// Starts recording and returns the wall-clock moment recording began: the sync point between
    /// the video and the driver log.
    public func start() async throws -> Date {
        try self.process.start { [weak self] line in
            self?.received(line: line)
        }

        // simctl says "Recording started" once frames are being captured.
        for _ in 0..<200 {
            if let startTime = self.recordedStart() {
                return startTime
            }

            if !self.process.isRunning {
                break
            }

            try await Task.sleep(for: .milliseconds(25))
        }

        self.process.interrupt()
        throw SimulatorError.recordingDidNotStart(self.recordedOutput())
    }

    /// Asks simctl to stop recording, without waiting for it to finish the file. Safe to call
    /// more than once: SIGINT is sent only the first time (a second one while simctl is
    /// finishing the file could leave it unplayable).
    public func interrupt() {
        self.lock.lock()
        let first = !self.interrupted
        self.interrupted = true
        self.lock.unlock()

        if first {
            self.process.interrupt()
        }
    }

    /// Stops recording with SIGINT, the only signal that makes simctl finish the file properly,
    /// and waits for the file to be finished.
    public func stop() async {
        self.interrupt()
        _ = await self.process.wait()
    }

    private func received(line: String) {
        self.lock.withLock {
            self.output.append(line)

            if self.startTime == nil && line.contains("Recording started") {
                self.startTime = Date()
            }
        }
    }

    private func recordedStart() -> Date? {
        return self.lock.withLock {
            return self.startTime
        }
    }

    private func recordedOutput() -> String {
        return self.lock.withLock {
            return self.output.joined(separator: "\n")
        }
    }
}
