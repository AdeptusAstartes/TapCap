//
//  FrameWriter.swift
//  Adept
//
//  Created on 12/17/26.
//

import AVFoundation
import CoreVideo

/// What both writers share: one video input fed from a pool of Metal-compatible BGRA buffers, tagged
/// with the recording's colors and turned like it.
struct FrameWriter {
    let url: URL
    let writer: AVAssetWriter
    let input: AVAssetWriterInput
    let adaptor: AVAssetWriterInputPixelBufferAdaptor

    init(url: URL, fileType: AVFileType, settings: [String: Any], info: VideoInfo) throws {
        try? FileManager.default.removeItem(at: url)

        self.url = url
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

    func append(buffer: CVPixelBuffer, at time: CMTime) async throws {
        while !self.input.isReadyForMoreMediaData {
            try await Task.sleep(for: .milliseconds(2))
        }

        guard self.adaptor.append(buffer, withPresentationTime: time) else {
            throw VideoError.writeFailed(self.url, self.writer.error)
        }
    }

    func finish() async throws {
        self.input.markAsFinished()
        await self.writer.finishWriting()

        if self.writer.status != .completed {
            throw VideoError.writeFailed(self.url, self.writer.error)
        }
    }
}
