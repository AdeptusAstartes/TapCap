//
//  AppTouchLog.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
@testable import TapCapCore

/// What the test bed's app says it was touched with, which is what TapCap's touches are checked against.
/// Debug builds log every touch (see "Ground truth" in TestBed/README.md):
///
///     touch phase=down id=0 x=640.0 y=1476.0 uptime=2654.017000 wall=1797470902.375000 rotation=0
final class AppTouchLog: @unchecked Sendable {
    private let process: StreamingProcess
    private let sample: @Sendable ([String: String]) -> FingerSample?
    private let lock = NSLock()
    private var samples: [FingerSample] = []

    private init(process: StreamingProcess, sample: @escaping @Sendable ([String: String]) -> FingerSample?) {
        self.process = process
        self.sample = sample
    }

    /// Starts listening to the app on a simulator, which shares the Mac's clock.
    static func start(simulator: SimulatorDevice) async throws -> AppTouchLog {
        let scale = try await simulator.display().scale
        let process = StreamingProcess(executable: "/usr/bin/xcrun", arguments: [
            "simctl", "spawn", simulator.id, "log", "stream", "--level", "debug", "--predicate",
            "subsystem == \"com.example.gestures\" AND category == \"Touches\""
        ])

        return try await Self.start(log: AppTouchLog(process: process) { fields in
            guard let time = fields["wall"].flatMap(Double.init), let finger = fields["id"].flatMap(Int.init),
                  let x = fields["portraitX"].flatMap(Double.init), let y = fields["portraitY"].flatMap(Double.init) else {
                return nil
            }

            return FingerSample(time: Date(timeIntervalSince1970: time), finger: finger, down: ["began", "moved"].contains(fields["phase"]),
                                point: VideoPoint(x: x * scale, y: y * scale))
        })
    }

    /// Starts listening to the app on an emulator. Its wall clock can be seconds off the Mac's, so the
    /// difference is measured, a different way from how TapCap does it: asking for the time.
    static func start(emulator: EmulatorDevice) async throws -> AppTouchLog {
        let display = try await emulator.display()
        let screen = CGSize(width: display.width, height: display.height)
        let offset = try await Self.clockOffset(emulator: emulator)
        let process = StreamingProcess(executable: try AndroidSDK.adb(), arguments: ["-s", emulator.id, "logcat", "-T", "1", "-v", "raw", "-s", "TouchLog"])

        return try await Self.start(log: AppTouchLog(process: process) { fields in
            guard let time = fields["wall"].flatMap(Double.init), let finger = fields["id"].flatMap(Int.init),
                  let x = fields["x"].flatMap(Double.init), let y = fields["y"].flatMap(Double.init),
                  let rotation = fields["rotation"].flatMap(Int.init).flatMap({ degrees in
                      return ScreenRotation(rawValue: degrees / 90)
                  }) else {
                return nil
            }

            return FingerSample(time: Date(timeIntervalSince1970: time + offset), finger: finger, down: ["down", "move"].contains(fields["phase"]),
                                point: rotation.upright(point: VideoPoint(x: x, y: y), screen: screen))
        })
    }

    /// The touches the app got during a take, in the take's time, and stops listening.
    func finish(recordingStart: Date, scale: Double) async -> [Touch] {
        try? await Task.sleep(for: .milliseconds(500))
        self.process.interrupt()

        let samples = self.lock.withLock {
            return self.samples
        }

        return FingerTracker.touches(samples: samples, recordingStart: recordingStart, duration: .greatestFiniteMagnitude, scale: scale)
    }

    private static func start(log: AppTouchLog) async throws -> AppTouchLog {
        let listening = Date()

        try log.process.start { [weak log] line in
            log?.received(line: line, since: listening)
        }

        // Log streams miss what happens in their first moments.
        try await Task.sleep(for: .seconds(1))
        return log
    }

    private func received(line: String, since start: Date) {
        guard let touch = line.range(of: "touch phase=") else {
            return
        }

        var fields: [String: String] = [:]

        for field in line[touch.lowerBound...].split(separator: " ") {
            let parts = field.split(separator: "=")

            if parts.count == 2 {
                fields[String(parts[0])] = String(parts[1])
            }
        }

        guard let sample = self.sample(fields), sample.time >= start else {
            return
        }

        self.lock.withLock {
            self.samples.append(sample)
        }
    }

    /// Seconds to add to the emulator's clock to get the Mac's: the best of a few tries.
    private static func clockOffset(emulator: EmulatorDevice) async throws -> Double {
        var best = (trip: Double.infinity, offset: 0.0)

        for _ in 0..<5 {
            let before = Date().timeIntervalSince1970
            let answer = try await AndroidSDK.shell(serial: emulator.id, command: "date +%s.%N")
            let after = Date().timeIntervalSince1970

            if let time = Double(answer.trimmingCharacters(in: .whitespacesAndNewlines)), after - before < best.trip {
                best = (after - before, (before + after) / 2 - time)
            }
        }

        return best.offset
    }
}
