//
//  AppOpenedLog.swift
//  TapCap
//
//  Created on 12/23/26.
//

import Foundation

/// Reads when an app was open from the simulator's log. Its home screen (SpringBoard) shows an app's launch
/// screen until the app has something of its own to show, and logs when it does. The tools running the test
/// can't say as well: Maestro reports `launchApp` as done while the home screen is still showing.
///
/// This log's wording isn't an API. Everything that depends on it lives here, with tests built from real lines
/// (Xcode 27.2, iOS 27.2).
enum AppOpenedLog {

    /// `log show` predicate for just these lines. They're kept by the simulator, so there's no need to stream them.
    private static let predicate = "process == \"SpringBoard\" AND eventMessage CONTAINS \"didUpdateContentState\""

    static func appOpened(udid: String, after start: Date) async -> Date? {
        let seconds = Int(Date().timeIntervalSince(start).rounded(.up))
        let output = try? await Shell.run(executable: "/usr/bin/xcrun", arguments: [
            "simctl", "spawn", udid, "log", "show", "--last", "\(seconds)s", "--style", "ndjson", "--predicate", Self.predicate
        ])
        return output.flatMap { log in
            return Self.appOpened(log: log, after: start)
        }
    }

    /// The first time after a moment that an app had something to show, in the output of `log show --style ndjson`:
    ///
    ///     _updateDeferringRules(didUpdateContentState) sceneID:com.example.app-CFF0… hasParent:YES contentState:ready …
    static func appOpened(log: String, after start: Date) -> Date? {
        for line in log.split(whereSeparator: \.isNewline) {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let message = object["eventMessage"] as? String,
                  let timestamp = object["timestamp"] as? String,
                  let time = RecapLog.date(timestamp: timestamp),
                  let match = message.firstMatch(of: /sceneID:(\S+) .*contentState:ready/) else {
                continue
            }

            // UI tests and Maestro's driver run in an app of their own, which isn't the one being tested.
            if time > start && !match.1.contains(".xctrunner") {
                return time
            }
        }

        return nil
    }
}
