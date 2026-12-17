//
//  ScreenHistory.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import CoreVideo
import Foundation
import Metal
import MetalPerformanceShaders

/// The last few seconds of the simulator's screen, so the live view during a take can show the
/// screen as it was a moment ago. Each touch reaches Adept a little after it happens; showing the
/// screen late by a fixed amount (the live view delay, in Settings) lets every touch be drawn at
/// the moment it really happened.
///
/// Frames are kept at half resolution (about 3 MB each), copied on the GPU.
@MainActor
final class ScreenHistory {

    /// How far behind the simulator the live view runs during a take.
    let delay: Double

    // Frames are kept a little longer than the delay, so there's always one old enough.
    private var keep: Double {
        return self.delay + 0.5
    }

    // At most this many copies a second, however fast the simulator draws.
    private static let framesPerSecond = 30.0

    private let renderer: TouchRenderer
    private let scaler: MPSImageBilinearScale
    private var pool: CVPixelBufferPool?
    private var poolSize = CGSize.zero
    private var frames: [(time: Date, frame: CVPixelBuffer)] = []
    private var lastCopy = Date.distantPast

    init(renderer: TouchRenderer, delay: Double) {
        self.renderer = renderer
        self.delay = delay
        self.scaler = MPSImageBilinearScale(device: renderer.device)
    }

    /// Keeps a copy of the screen as it is now, if it's been long enough since the last copy.
    func record(frame: CVPixelBuffer, at time: Date) {
        guard time.timeIntervalSince(self.lastCopy) >= 1 / Self.framesPerSecond,
              let copy = self.halfSizeCopy(of: frame) else {
            return
        }

        self.lastCopy = time
        self.frames.append((time, copy))

        // Drop what's too old, keeping the newest of those (still the screen at the delay, if
        // the simulator hasn't drawn since).
        let cutoff = time.addingTimeInterval(-self.keep)

        while self.frames.count > 1 && self.frames[1].time < cutoff {
            self.frames.removeFirst()
        }
    }

    /// The screen as it was at a moment: the newest frame copied at or before it, or the oldest
    /// one kept if there's nothing that old yet.
    func frame(at time: Date) -> CVPixelBuffer? {
        let shown = self.frames.last { entry in
            return entry.time <= time
        }

        return shown?.frame ?? self.frames.first?.frame
    }

    func clear() {
        self.frames = []
        self.lastCopy = .distantPast
    }

    private func halfSizeCopy(of frame: CVPixelBuffer) -> CVPixelBuffer? {
        let size = CGSize(width: CVPixelBufferGetWidth(frame) / 2, height: CVPixelBufferGetHeight(frame) / 2)

        if self.pool == nil || size != self.poolSize {
            self.pool = self.makePool(size: size)
            self.poolSize = size
            self.frames = []
        }

        var copy: CVPixelBuffer?

        guard let pool = self.pool else {
            return nil
        }

        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &copy)

        guard let copy,
              let source = try? self.renderer.wrap(pixelBuffer: frame),
              let destination = try? self.renderer.wrap(pixelBuffer: copy),
              let sourceTexture = CVMetalTextureGetTexture(source),
              let destinationTexture = CVMetalTextureGetTexture(destination),
              let commandBuffer = self.renderer.queue.makeCommandBuffer() else {
            return nil
        }

        self.scaler.encode(commandBuffer: commandBuffer, sourceTexture: sourceTexture, destinationTexture: destinationTexture)

        // The wrappers have to live until the GPU is done with them.
        let held = HeldTextures(textures: [source, destination])

        commandBuffer.addCompletedHandler { buffer in
            held.release()
        }

        commandBuffer.commit()
        return copy
    }

    private func makePool(size: CGSize) -> CVPixelBufferPool? {
        let attributes = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey: Int(size.width),
            kCVPixelBufferHeightKey: Int(size.height),
            kCVPixelBufferMetalCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()
        ] as CFDictionary
        var pool: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, attributes, &pool)
        return pool
    }
}

/// Keeps Metal texture wrappers alive until the GPU has finished with them. They're only held
/// and then let go, never used, so passing them to the GPU's completion thread is safe.
private final class HeldTextures: @unchecked Sendable {
    private var textures: [CVMetalTexture]

    init(textures: [CVMetalTexture]) {
        self.textures = textures
    }

    func release() {
        self.textures = []
    }
}
