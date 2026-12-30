//
//  FrameWriter.swift
//  TapCap
//
//  Created on 12/17/26.
//

import AVFoundation
import CoreVideo

/// What both writers share: one video input fed from a pool of Metal-compatible BGRA buffers, tagged
/// with the recording's colors and turned like it, and for a finished video, its sound.
struct FrameWriter {
    let url: URL
    let writer: AVAssetWriter
    let input: AVAssetWriterInput
    let adaptor: AVAssetWriterInputPixelBufferAdaptor
    let sound: SoundTrack?
    let duration: Double

    init(url: URL, fileType: AVFileType, settings: [String: Any], info: VideoInfo, sound: SoundTrack? = nil) throws {
        try? FileManager.default.removeItem(at: url)

        self.url = url
        self.sound = sound
        self.duration = info.duration
        self.writer = try AVAssetWriter(outputURL: url, fileType: fileType)
        self.input = AVAssetWriterInput(mediaType: .video, outputSettings: info.tagged(settings: settings))
        self.input.expectsMediaDataInRealTime = false
        self.input.transform = info.transform
        self.adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: self.input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: info.width,
            kCVPixelBufferHeightKey as String: info.height,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ])

        guard self.writer.canAdd(self.input) else {
            throw VideoError.cantAddInput(url)
        }

        self.writer.add(self.input)

        if let sound {
            guard self.writer.canAdd(sound.input) else {
                throw VideoError.cantAddInput(url)
            }

            self.writer.add(sound.input)
        }
    }

    func start() throws {
        guard self.writer.startWriting() else {
            throw VideoError.writeFailed(self.url, self.writer.error)
        }

        self.writer.startSession(atSourceTime: .zero)
    }

    func makeBuffer() throws -> CVPixelBuffer {
        guard let pool = self.adaptor.pixelBufferPool else {
            throw VideoError.noPixelBuffer
        }

        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)

        guard let buffer else {
            throw VideoError.noPixelBuffer
        }

        return buffer
    }

    /// Throws if the render has been stopped, which ends the writer's work: every frame comes through here.
    func append(buffer: CVPixelBuffer, at time: CMTime) async throws {
        if Task.isCancelled {
            self.writer.cancelWriting()
            throw CancellationError()
        }

        try await self.writer.waitUntilReady(video: self.input, sound: self.sound, duration: self.duration, url: self.url)

        guard self.adaptor.append(buffer, withPresentationTime: time) else {
            throw VideoError.writeFailed(self.url, self.writer.error)
        }

        try self.sound?.appendWhileReady(until: min(time.seconds + 0.5, self.duration), writer: self.writer, url: self.url)
    }

    func finish() async throws {
        // The picture is done first, so the rest of the sound isn't held back waiting for more of it.
        self.input.markAsFinished()
        try await self.sound?.append(until: self.duration, writer: self.writer, url: self.url)
        self.sound?.finishIfWritten(until: self.duration)
        await self.writer.finishWriting()

        if self.writer.status != .completed {
            throw VideoError.writeFailed(self.url, self.writer.error)
        }
    }
}
