//
//  EmulatorClock.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

public enum EmulatorClockError: Error, CustomStringConvertible {
    case noAnswer

    public var description: String {
        switch self {
        case .noAnswer:
            return "The emulator didn't say how long it's been running, so its touches can't be lined up with the recording."
        }
    }
}

/// Lines up an emulator's clock with the Mac's.
///
/// Android times touches by uptime (seconds since it booted), so all that's needed is the moment
/// uptime was 0. The emulator's wall clock is no help: it falls behind whenever the Mac sleeps, by
/// seconds. So this is measured for every take.
enum EmulatorClock {

    /// When the emulator's uptime was 0, on the Mac's clock, to about a millisecond.
    ///
    /// The emulator prints its uptime 100 times, and each time it arrives here the Mac's clock is read.
    /// A line can only arrive late, and `/proc/uptime` only rounds down (to 10 ms), so every line puts
    /// the moment too late, and the earliest is the closest.
    static func bootedAt(serial: String) async throws -> Date {
        let earliest = EarliestDate()
        let process = StreamingProcess(executable: try AndroidSDK.adb(), arguments: [
            "-s", serial, "shell", "i=0; while [ $i -lt 100 ]; do read up idle < /proc/uptime; echo $up; i=$((i+1)); sleep 0.003; done"
        ])

        try process.start { line in
            let arrived = Date()

            if let uptime = Double(line.trimmingCharacters(in: .whitespaces)) {
                earliest.add(date: arrived.addingTimeInterval(-uptime))
            }
        }

        _ = await process.wait()

        guard let bootedAt = earliest.date() else {
            throw EmulatorClockError.noAnswer
        }

        return bootedAt
    }
}

/// The earliest of the dates it's given, from any thread.
private final class EarliestDate: @unchecked Sendable {
    private let lock = NSLock()
    private var earliest: Date?

    func add(date: Date) {
        self.lock.withLock {
            self.earliest = min(self.earliest ?? date, date)
        }
    }

    func date() -> Date? {
        return self.lock.withLock {
            return self.earliest
        }
    }
}
