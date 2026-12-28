//
//  GetEventTouchSource.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Touches made by hand in the emulator, live, every finger (see `GetEventLog`).
public final class GetEventTouchSource: TouchSource, @unchecked Sendable {
    private let serial: String
    private let screen: CGSize
    private let lock = NSLock()
    private var process: StreamingProcess?
    private var log: GetEventLog?
    private var samples: [FingerSample] = []

    /// - Parameters:
    ///   - serial: the emulator's adb serial number.
    ///   - screen: the upright screen's size, in pixels.
    public init(serial: String, screen: CGSize) {
        self.serial = serial
        self.screen = screen
    }

    public func prepare() async throws {
        let log = GetEventLog(screen: self.screen, bootedAt: try await EmulatorClock.bootedAt(serial: self.serial))

        // With a terminal (-tt), getevent sends each line at once instead of saving them up.
        let process = StreamingProcess(executable: try AndroidSDK.adb(), arguments: ["-s", self.serial, "shell", "-tt", "getevent", "-lt"])

        self.lock.withLock {
            self.log = log
            self.process = process
        }

        try process.start { [weak self] line in
            self?.received(line: line)
        }
    }

    public func watch(recordingStart: Date, scale: Double, touch: @escaping @Sendable (Int, Touch) -> Void) async {
        let tracker = FingerTracker(recordingStart: recordingStart, scale: scale)
        var read = 0

        while !Task.isCancelled {
            let new = self.samples(after: read)
            read += new.count
            var changed: [Int: Touch] = [:]

            for sample in new where sample.time >= recordingStart {
                if let (id, found) = tracker.add(sample: sample) {
                    changed[id] = found
                }
            }

            for (id, found) in changed.sorted(by: { first, second in
                return first.key < second.key
            }) {
                touch(id, found)
            }

            try? await Task.sleep(for: Self.watchInterval)
        }
    }

    public func finish(recordingStart: Date, duration: Double, scale: Double) async -> TouchReading {
        self.stop()
        return TouchReading(touches: FingerTracker.touches(samples: self.samples(after: 0), recordingStart: recordingStart, duration: duration, scale: scale))
    }

    public func stop() {
        let process = self.lock.withLock {
            return self.process
        }

        process?.interrupt()
    }

    private func received(line: String) {
        self.lock.withLock {
            self.samples += self.log?.samples(line: line) ?? []
        }
    }

    private func samples(after count: Int) -> [FingerSample] {
        return self.lock.withLock {
            return Array(self.samples.dropFirst(count))
        }
    }
}
