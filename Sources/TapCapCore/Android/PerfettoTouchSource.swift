//
//  PerfettoTouchSource.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

public enum PerfettoError: Error, CustomStringConvertible {
    case didNotStart(String)

    public var description: String {
        switch self {
        case .didNotStart(let output):
            return "Android's trace recorder (Perfetto) didn't start: \(output)"
        }
    }
}

/// Every touch Android handles, whoever made it, from a Perfetto trace (see `PerfettoTrace`). Android
/// hands Perfetto the touches up to 5 s late, whatever the settings, so they're read after the take and
/// aren't shown live.
public final class PerfettoTouchSource: TouchSource, @unchecked Sendable {

    /// Records for at most an hour, in case nothing stops it.
    private static let config = """
        buffers { size_kb: 32768 fill_policy: RING_BUFFER }
        data_sources { config { name: "android.input.inputevent" android_input_event_config { mode: TRACE_MODE_TRACE_ALL trace_dispatcher_input_events: true } } }
        duration_ms: 3600000
        """

    private let serial: String
    private let emptyProblem: String?

    /// The trace on the emulator. Perfetto may only write to this folder.
    private let trace = "/data/misc/perfetto-traces/tapcap-\(UUID().uuidString).pftrace"
    private let lock = NSLock()
    private var processID: Int?

    /// - Parameters:
    ///   - serial: the emulator's adb serial number.
    ///   - emptyProblem: what to say if Android saw no touches.
    public init(serial: String, emptyProblem: String? = nil) {
        self.serial = serial
        self.emptyProblem = emptyProblem
    }

    /// Starts the trace, and returns once it's recording.
    public func prepare() async throws {
        let output = try await AndroidSDK.shell(serial: self.serial, command: "echo '\(Self.config)' | perfetto --txt -c - -o \(self.trace) --background-wait")

        guard let processID = Int(output.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw PerfettoError.didNotStart(output)
        }

        self.lock.withLock {
            self.processID = processID
        }
    }

    public func watch(recordingStart: Date, scale: Double, touch: @escaping @Sendable (Int, Touch) -> Void) async {
    }

    public func finish(recordingStart: Date, duration: Double, scale: Double) async -> TouchReading {
        do {
            let samples = PerfettoTrace.samples(trace: try await self.read(), bootedAt: try await EmulatorClock.bootedAt(serial: self.serial))
            let touches = FingerTracker.touches(samples: samples, recordingStart: recordingStart, duration: duration, scale: scale)
            return TouchReading(touches: touches, problem: touches.isEmpty ? self.emptyProblem : nil)
        } catch {
            return TouchReading(touches: [], problem: "Couldn't read Android's touch trace: \(error)")
        }
    }

    public func stop() {
        guard let processID = self.recordingProcess() else {
            return
        }

        let serial = self.serial
        let trace = self.trace

        Task {
            try? await AndroidSDK.shell(serial: serial, command: Self.stopCommand(processID: processID) + "; rm -f \(trace)")
        }
    }

    /// Stops the trace and brings it to the Mac.
    private func read() async throws -> Data {
        guard let processID = self.recordingProcess() else {
            throw PerfettoError.didNotStart("")
        }

        let local = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        defer {
            try? FileManager.default.removeItem(at: local)
        }

        try await AndroidSDK.shell(serial: self.serial, command: Self.stopCommand(processID: processID))
        try await AndroidSDK.pull(serial: self.serial, from: self.trace, to: local)
        return try Data(contentsOf: local)
    }

    /// Stops Perfetto and waits while it finishes its file, which is empty until then.
    ///
    /// It looks for the process in /proc rather than asking with `kill -0`: Android 17 refuses that for Perfetto,
    /// which looks the same as Perfetto having ended, so the file was sometimes read while still empty.
    private static func stopCommand(processID: Int) -> String {
        return "kill \(processID); while [ -d /proc/\(processID) ]; do sleep 0.05; done"
    }

    private func recordingProcess() -> Int? {
        return self.lock.withLock {
            return self.processID
        }
    }
}
