//
//  MaestroLogSource.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

/// Touches from Maestro's iOS driver log (`xctest_runner_*.log`). The log is found by asking the
/// OS which file the driver's `xcodebuild` writes to, so the source must finish before the
/// runner stops the driver.
public final class MaestroLogSource: TouchSource, @unchecked Sendable {
    public let udid: String
    private let lock = NSLock()
    private var foundLog: URL?

    public init(udid: String) {
        self.udid = udid
    }

    /// Finds the driver log while the flow runs and reports each new touch as soon as it's
    /// written. The log is found once, then only what's added to it is read, every 50 ms, so the
    /// delay doesn't grow with the log.
    public func watch(recordingStart: Date, scale: Double, touch: @escaping @Sendable (Int, Touch) -> Void) async {
        var log: URL?

        while !Task.isCancelled && log == nil {
            if let driver = try? await Maestro.driver(udid: self.udid) {
                log = await Maestro.driverLog(of: driver)
            }

            if log == nil {
                try? await Task.sleep(for: .milliseconds(200))
            }
        }

        guard let log else {
            return
        }

        self.keep(log: log)

        guard let tail = LogTail(url: log) else {
            return
        }

        // Each driver log line is a whole touch, so each gets its own ID.
        var nextID = 0

        while !Task.isCancelled {
            let text = tail.newLines()

            if !text.isEmpty {
                let events = DriverLog.events(in: text)

                for found in Touch.touches(from: events, recordingStart: recordingStart, duration: .greatestFiniteMagnitude, scale: scale) {
                    touch(nextID, found)
                    nextID += 1
                }
            }

            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    public func finish(recordingStart: Date, duration: Double, scale: Double) async -> TouchReading {
        var log = self.keptLog()

        if log == nil, let driver = try? await Maestro.driver(udid: self.udid) {
            log = await Maestro.driverLog(of: driver)
        }

        if log == nil {
            log = Maestro.newestDriverLog(since: recordingStart)
        }

        guard let log else {
            return TouchReading(touches: [], problem: "Couldn't find Maestro's driver log (xctest_runner_*.log), so there are no touches to draw.")
        }

        let touches = (try? Self.touches(log: log, recordingStart: recordingStart, duration: duration, scale: scale)) ?? []
        return TouchReading(touches: touches, log: log)
    }

    /// The touches in a driver log, in video time.
    public static func touches(log: URL, recordingStart: Date, duration: Double, scale: Double) throws -> [Touch] {
        let events = try DriverLog.events(at: log)
        return Touch.touches(from: events, recordingStart: recordingStart, duration: duration, scale: scale)
    }

    private func keep(log: URL) {
        self.lock.lock()
        self.foundLog = log
        self.lock.unlock()
    }

    private func keptLog() -> URL? {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.foundLog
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
