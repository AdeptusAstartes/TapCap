//
//  MaestroAndroidTouchSource.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// The touches of a Maestro flow on an emulator. Maestro's log has them as they happen, so it's what's
/// shown live; a Perfetto trace has the path each one really took, so its touches are the ones kept.
/// On an emulator without that trace (a Google Play image), the log's are kept.
public final class MaestroAndroidTouchSource: TouchSource, @unchecked Sendable {
    private let serial: String
    private let screen: CGSize
    private let trace: PerfettoTouchSource?
    private let lock = NSLock()
    private var rotation = ScreenRotation.upright

    /// - Parameters:
    ///   - serial: the emulator's adb serial number.
    ///   - screen: the upright screen's size, in pixels.
    ///   - trace: nil if the emulator can't trace touches.
    init(serial: String, screen: CGSize, trace: PerfettoTouchSource?) {
        self.serial = serial
        self.screen = screen
        self.trace = trace
    }

    public func prepare() async throws {
        let rotation = try await Emulator.rotation(serial: self.serial)

        self.lock.withLock {
            self.rotation = rotation
        }

        try await self.trace?.prepare()
    }

    public func watch(recordingStart: Date, scale: Double, touch: @escaping @Sendable (Int, Touch) -> Void) async {
        var found: URL?

        while !Task.isCancelled && found == nil {
            found = self.findLog(since: recordingStart)

            if found == nil {
                try? await Task.sleep(for: .milliseconds(200))
            }
        }

        guard let found, let tail = LogTail(url: found) else {
            return
        }

        var log = self.makeLog(recordingStart: recordingStart)
        var id = 0

        while !Task.isCancelled {
            for line in tail.newLines().split(whereSeparator: \.isNewline) {
                for next in log.touches(line: String(line)) {
                    touch(id, next)
                    id += 1
                }
            }

            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    public func finish(recordingStart: Date, duration: Double, scale: Double) async -> TouchReading {
        let traced = await self.trace?.finish(recordingStart: recordingStart, duration: duration, scale: scale)

        if let traced, !traced.touches.isEmpty {
            return traced
        }

        guard let url = self.findLog(since: recordingStart), let text = try? String(contentsOf: url, encoding: .utf8) else {
            return TouchReading(touches: [], problem: "Couldn't find Maestro's log (~/.maestro/tests/…/maestro.log), so there are no touches to draw.")
        }

        var log = self.makeLog(recordingStart: recordingStart)
        var reading = TouchReading(touches: text.split(whereSeparator: \.isNewline).flatMap { line in
            return log.touches(line: String(line))
        }.filter { touch in
            return touch.start >= 0 && touch.start <= duration
        })

        if let problem = traced?.problem, !reading.touches.isEmpty {
            reading.warnings.append("\(problem) Touches come from Maestro's log instead.")
        }

        return reading
    }

    public func stop() {
        self.trace?.stop()
    }

    private func makeLog(recordingStart: Date) -> MaestroAndroidLog {
        let rotation = self.lock.withLock {
            return self.rotation
        }

        return MaestroAndroidLog(recordingStart: recordingStart, screen: self.screen, rotation: rotation)
    }

    /// The log of the run on this emulator. Every `maestro test` makes a folder named for when it
    /// started, and its log names the device.
    private func findLog(since start: Date) -> URL? {
        let tests = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".maestro/tests")
        let folders = (try? FileManager.default.contentsOfDirectory(at: tests, includingPropertiesForKeys: [.creationDateKey])) ?? []

        return folders.filter { folder in
            let created = try? folder.resourceValues(forKeys: [.creationDateKey]).creationDate
            return (created ?? .distantPast) >= start
        }.map { folder in
            return folder.appendingPathComponent("maestro.log")
        }.first { log in
            let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
            return text.contains("Selected device \(self.serial) ")
        }
    }
}
