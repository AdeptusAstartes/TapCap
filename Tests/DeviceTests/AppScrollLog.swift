//
//  AppScrollLog.swift
//  TapCap
//
//  Created on 12/29/26.
//

import Foundation
@testable import TapCapCore

/// How far the test bed's list has scrolled, as the app itself says: `scroll x=0.00 y=200.00`.
final class AppScrollLog: @unchecked Sendable {
    private let process: StreamingProcess
    private let lock = NSLock()
    private var last: Double?

    private init(udid: String) {
        self.process = StreamingProcess(executable: "/usr/bin/xcrun", arguments: [
            "simctl", "spawn", udid, "log", "stream", "--level", "debug", "--predicate",
            "subsystem == \"com.example.gestures\" AND category == \"Scroll\""
        ])
    }

    static func start(udid: String) async throws -> AppScrollLog {
        let log = AppScrollLog(udid: udid)

        try log.process.start { [weak log] line in
            log?.received(line: line)
        }

        // Log streams miss what happens in their first moments.
        try await Task.sleep(for: .seconds(1))
        return log
    }

    /// How far down the list ended up, in points, and stops listening. Nil if it never said.
    func finish() async -> Double? {
        try? await Task.sleep(for: .milliseconds(500))
        self.process.interrupt()

        return self.lock.withLock {
            return self.last
        }
    }

    private func received(line: String) {
        guard let match = line.firstMatch(of: /scroll x=\S+ y=(-?[\d.]+)/), let offset = Double(match.1) else {
            return
        }

        self.lock.withLock {
            self.last = offset
        }
    }
}
