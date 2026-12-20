//
//  EmulatorLiveScreen.swift
//  TapCap
//
//  Created on 12/17/26.
//

import CoreVideo
import Foundation

/// An emulator's screen for the live view, from the same stream recordings use
/// (see `EmulatorScreenStream`).
final class EmulatorLiveScreen: LiveScreen, @unchecked Sendable {

    var size: CGSize {
        guard let frame = self.currentFrame() else {
            return .zero
        }

        return CGSize(width: CVPixelBufferGetWidth(frame), height: CVPixelBufferGetHeight(frame))
    }

    private let stream: EmulatorScreenStream
    private let lock = NSLock()
    private var frame: CVPixelBuffer?
    private var pool: CVPixelBufferPool?

    /// What went wrong, once the stream has ended.
    private var ending: String?

    /// Connects to an emulator, and returns once its first frame is here.
    ///
    /// - Parameter serial: the emulator's adb serial number.
    init(serial: String) async throws {
        self.stream = try await EmulatorScreenStream(serial: serial)

        try self.stream.start { [weak self] image in
            self?.received(image: image)
        } ended: { [weak self] problem in
            self?.ended(problem: problem)
        }

        for _ in 0..<200 {
            if self.currentFrame() != nil {
                return
            }

            if self.recordedEnding() != nil {
                break
            }

            try await Task.sleep(for: .milliseconds(25))
        }

        self.stream.stop()
        throw EmulatorScreenError.noImages(self.recordedEnding() ?? "")
    }

    deinit {
        self.stream.stop()
    }

    func currentFrame() -> CVPixelBuffer? {
        return self.lock.withLock {
            return self.frame
        }
    }

    func stop() {
        self.stream.stop()
    }

    /// Called on the stream's queue, one image at a time.
    private func received(image: EmulatorImage) {
        if self.pool == nil {
            CVPixelBufferPoolCreate(nil, nil, [
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey: image.size.width,
                kCVPixelBufferHeightKey: image.size.height,
                kCVPixelBufferMetalCompatibilityKey: true
            ] as CFDictionary, &self.pool)
        }

        guard let frame = try? image.makeBuffer(pool: self.pool) else {
            return
        }

        self.lock.withLock {
            self.frame = frame
        }
    }

    private func ended(problem: String) {
        self.lock.withLock {
            self.ending = problem
        }
    }

    private func recordedEnding() -> String? {
        return self.lock.withLock {
            return self.ending
        }
    }
}
