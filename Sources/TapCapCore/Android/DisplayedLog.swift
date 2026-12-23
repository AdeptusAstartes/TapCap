//
//  DisplayedLog.swift
//  TapCap
//
//  Created on 12/23/26.
//

import Foundation

/// Reads when an app was open from Android's log, which says when an app's first screen is drawn.
///
/// This log's wording isn't an API. Everything that depends on it lives here, with tests built from real lines
/// (Android 17).
enum DisplayedLog {

    static func appOpened(serial: String, after start: Date) async -> Date? {
        guard let bootedAt = try? await EmulatorClock.bootedAt(serial: serial),
              let log = try? await AndroidSDK.shell(serial: serial, command: "logcat -d -v monotonic -s ActivityTaskManager:I") else {
            return nil
        }

        return Self.appOpened(log: log, bootedAt: bootedAt, after: start)
    }

    /// The first time after a moment that an app's screen was drawn. Lines are timed by uptime (see `EmulatorClock`):
    ///
    ///     49.887   655   676 I ActivityTaskManager: Displayed com.example.app/.MainActivity for user 0: +836ms
    static func appOpened(log: String, bootedAt: Date, after start: Date) -> Date? {
        for line in log.split(whereSeparator: \.isNewline) {
            guard let match = line.firstMatch(of: /^\s*([\d.]+) .+ ActivityTaskManager: Displayed [^\/\s]+\/(\S+)/), let uptime = Double(match.1) else {
                continue
            }

            let time = bootedAt.addingTimeInterval(uptime)

            // Android's test library opens empty screens of its own around the app's.
            if time > start && !match.2.hasPrefix("androidx.test.") {
                return time
            }
        }

        return nil
    }
}
