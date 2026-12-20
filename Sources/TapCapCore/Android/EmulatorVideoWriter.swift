//
//  EmulatorVideoWriter.swift
//  TapCap
//
//  Created on 12/17/26.
//

import AVFoundation

/// Writes an emulator's images to a video as they arrive. Images come only when the screen changes, so
/// each stays up until the next, and the last until the video ends. Frames are always stored upright,
/// the way touches are placed.
final class EmulatorVideoWriter {

    /// The moment of the first image, which is time 0.
    let start: Date

    private let url: URL
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private var last: (buffer: CVPixelBuffer, time: CMTime)?

    /// - Parameters:
    ///   - first: the first image, for the video's size and start. It still has to be appended.
    ///   - rotation: how the screen is turned, for players to turn the video to match.
    init(url: URL, first: EmulatorImage, rotation: ScreenRotation) throws {
        self.url = url
        self.start = first.time

        try? FileManager.default.removeItem(at: url)
        self.writer = try AVAssetWriter(outputURL: url, fileType: .mov)

        // Android draws in sRGB, whose primaries are HD video's.
        self.input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: first.size.width,
            AVVideoHeightKey: first.size.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 30_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ],
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ]
        ])
        self.input.expectsMediaDataInRealTime = true
        self.input.transform = rotation.transform(screen: first.size)
        self.adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: self.input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: first.size.width,
            kCVPixelBufferHeightKey as String: first.size.height
        ])

        guard self.writer.canAdd(self.input) else {
            throw VideoError.cantAddInput(url)
        }

        self.writer.add(self.input)

        guard self.writer.startWriting() else {
            throw VideoError.writeFailed(url, self.writer.error)
        }

        self.writer.startSession(atSourceTime: .zero)
    }

    func append(image: EmulatorImage) throws {
        let time = self.time(of: image.time)

        // The emulator's timestamps can repeat, and a video's can't.
        if let last = self.last, time <= last.time {
            return
        }

        let buffer = try image.makeBuffer(pool: self.adaptor.pixelBufferPool)
        try self.append(buffer: buffer, at: time)
        self.last = (buffer, time)
    }

    /// Finishes the video, with the last image up until `end`.
    func finish(at end: Date) async throws {
        let time = self.time(of: end)

        if let last = self.last, time > last.time {
            try self.append(buffer: last.buffer, at: time)
        }

        self.input.markAsFinished()
        await self.writer.finishWriting()

        if self.writer.status != .completed {
            throw VideoError.writeFailed(self.url, self.writer.error)
        }
    }

    private func time(of date: Date) -> CMTime {
        return CMTime(seconds: date.timeIntervalSince(self.start), preferredTimescale: 90_000)
    }

    private func append(buffer: CVPixelBuffer, at time: CMTime) throws {
        while !self.input.isReadyForMoreMediaData && self.writer.status == .writing {
            usleep(1000)
        }

        guard self.adaptor.append(buffer, withPresentationTime: time) else {
            throw VideoError.writeFailed(self.url, self.writer.error)
        }
    }
}
