//
//  EmulatorRecording.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// A screen recording of an Android emulator, written as the emulator streams its screen
/// (see `EmulatorScreenStream`).
public final class EmulatorRecording: ScreenRecording, @unchecked Sendable {
    public let url: URL
    private let serial: String
    private let lock = NSLock()
    private var stream: EmulatorScreenStream?
    private var stoppedAt: Date?
    private var startTime: Date?

    /// Why the stream ended, once it has: what curl or the video writer said, or nothing.
    private var ending: String?

    // Used only on the stream's queue, and by `stop` once the stream has ended.
    private var writer: EmulatorVideoWriter?

    /// - Parameter serial: the emulator's adb serial number.
    public init(serial: String, url: URL) {
        self.serial = serial
        self.url = url
    }

    /// Starts recording and returns the moment of the first image, by the Mac's clock: the emulator
    /// sends the screen as it is, then every change.
    public func start() async throws -> Date {
        let rotation = try await Emulator.rotation(serial: self.serial)
        let stream = try await EmulatorScreenStream(serial: self.serial)

        self.lock.withLock {
            self.stream = stream
        }

        try stream.start { [weak self] image in
            self?.received(image: image, rotation: rotation)
        } ended: { [weak self] problem in
            self?.ended(problem: problem)
        }

        for _ in 0..<200 {
            if let startTime = self.recordedStart() {
                return startTime
            }

            if self.recordedEnding() != nil {
                break
            }

            try await Task.sleep(for: .milliseconds(25))
        }

        stream.stop()
        throw EmulatorScreenError.noImages(self.recordedEnding() ?? "")
    }

    public func interrupt() {
        let stream = self.lock.withLock {
            self.stoppedAt = self.stoppedAt ?? Date()
            return self.stream
        }

        stream?.stop()
    }

    public func stop() async {
        self.interrupt()

        while self.recordedEnding() == nil {
            try? await Task.sleep(for: .milliseconds(10))
        }

        let end = self.lock.withLock {
            return self.stoppedAt
        }

        // If the file can't be finished, the take finds it unreadable and says so.
        try? await self.writer?.finish(at: end ?? Date())
        self.writer = nil
    }

    private func received(image: EmulatorImage, rotation: ScreenRotation) {
        do {
            let writer = try self.writer ?? EmulatorVideoWriter(url: self.url, first: image, rotation: rotation)
            self.writer = writer
            try writer.append(image: image)

            self.lock.withLock {
                self.startTime = writer.start
            }
        } catch {
            self.ended(problem: String(describing: error))
            self.interrupt()
        }
    }

    /// Keeps the first reason: stopping because of a problem ends the stream too.
    private func ended(problem: String) {
        self.lock.withLock {
            self.ending = self.ending ?? problem
        }
    }

    private func recordedStart() -> Date? {
        return self.lock.withLock {
            return self.startTime
        }
    }

    private func recordedEnding() -> String? {
        return self.lock.withLock {
            return self.ending
        }
    }
}
