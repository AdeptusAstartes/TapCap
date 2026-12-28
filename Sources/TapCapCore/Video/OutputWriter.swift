//
//  OutputWriter.swift
//  TapCap
//
//  Created on 12/18/26.
//

import AVFoundation
import CoreGraphics

/// Writes a copy of a video at an output's size (see `VideoOutput`), upright and scaled evenly, letterboxed with a
/// color (or nothing, for the touch overlay) or filling the frame, as the output places it. It makes a take's
/// videos for an output from the ones at the size they were recorded, at a steady frame rate.
enum OutputWriter {

    /// What a copy is written as.
    enum Format {

        /// H.264, at 30 frames a second within App Store Connect's limits (High profile, level 4.0, about 11 Mbps),
        /// with a silent stereo track: App Store Connect wants audio in a preview, and other places don't mind it.
        case h264

        /// ProRes 4444 with alpha, for the touch overlay. The bars are clear.
        case proRes4444
    }

    /// - Parameters:
    ///   - output: places the picture in the frame.
    ///   - background: the color around the picture; ignored for ProRes 4444, whose bars are clear.
    ///   - progress: the fraction written, 0 to 1.
    @concurrent
    static func write(from source: URL, to url: URL, output: VideoOutput, size: CGSize, fps: Int, format: Format, background: RGBColor,
                      progress: @escaping (Double) -> Void) async throws {
        let asset = AVURLAsset(url: source)

        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw VideoError.noVideoTrack(source)
        }

        let duration = try await asset.load(.duration)
        let info = try await VideoInfo.load(url: source)
        let composition = try await self.composition(track: track, duration: duration, output: output, size: size, fps: fps, format: format,
                                                         background: background)

        let reader = try AVAssetReader(asset: asset)
        let frames = AVAssetReaderVideoCompositionOutput(videoTracks: [track], videoSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        frames.videoComposition = composition

        guard reader.canAdd(frames) else {
            throw VideoError.readFailed(source, reader.error)
        }

        reader.add(frames)

        try? FileManager.default.removeItem(at: url)
        // The same kind of file as the original: recording.mov, touch-overlay.mov, combined.mp4.
        let writer = try AVAssetWriter(outputURL: url, fileType: url.pathExtension.lowercased() == "mp4" ? .mp4 : .mov)
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: info.tagged(settings: self.videoSettings(size: size, fps: fps, format: format)))
        video.expectsMediaDataInRealTime = false
        let audio = format == .h264 ? SilentAudio() : nil

        for input in [video, audio?.input].compactMap({ input in
            return input
        }) {
            guard writer.canAdd(input) else {
                throw VideoError.cantAddInput(url)
            }

            writer.add(input)
        }

        guard reader.startReading(), writer.startWriting() else {
            throw VideoError.writeFailed(url, writer.error ?? reader.error)
        }

        writer.startSession(atSourceTime: .zero)

        while let frame = frames.copyNextSampleBuffer() {
            if Task.isCancelled {
                writer.cancelWriting()
                throw CancellationError()
            }

            // The writer interleaves the two, so the picture can be held up until the sound catches up with what
            // the encoder is still holding. Then more sound is written, never waiting on it.
            while !video.isReadyForMoreMediaData {
                try writer.checkWriting(url: url)

                if try audio?.appendWhileReady(until: duration.seconds, writer: writer, url: url) != true {
                    // All the sound is written: marked finished, so the writer stops holding the picture back
                    // waiting for more.
                    audio?.finishIfWritten(until: duration.seconds)
                    try await Task.sleep(for: .milliseconds(2))
                }
            }

            guard video.append(frame) else {
                throw VideoError.writeFailed(url, writer.error)
            }

            let time = CMSampleBufferGetPresentationTimeStamp(frame)
            try audio?.appendWhileReady(until: min(time.seconds + 0.5, duration.seconds), writer: writer, url: url)
            progress(min(time.seconds / max(duration.seconds, 0.001), 1))
        }

        if reader.status == .failed {
            throw VideoError.readFailed(source, reader.error)
        }

        // The picture is done first, so the rest of the sound isn't held back waiting for more of it.
        video.markAsFinished()
        try await audio?.append(until: duration.seconds, writer: writer, url: url)
        audio?.finishIfWritten(until: duration.seconds)
        await writer.finishWriting()

        if writer.status != .completed {
            throw VideoError.writeFailed(url, writer.error)
        }
    }

    /// Turns the picture upright, scales, and centers it where the output places it, at a steady frame rate.
    private static func composition(track: AVAssetTrack, duration: CMTime, output: VideoOutput, size: CGSize, fps: Int, format: Format,
                                    background: RGBColor) async throws -> AVVideoComposition {
        let stored = try await track.load(.naturalSize)
        let turn = try await track.load(.preferredTransform)

        // Where the turned picture lands, so it can be moved back to the origin before it's scaled.
        let turned = CGRect(origin: .zero, size: stored).applying(turn)
        let picture = output.picture(screen: turned.size, in: size)
        let scale = picture.width / turned.width
        let transform = turn
            .concatenating(CGAffineTransform(translationX: -turned.minX, y: -turned.minY))
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: picture.minX, y: picture.minY))

        var layer = AVVideoCompositionLayerInstruction.Configuration(assetTrack: track)
        layer.setTransform(transform, at: .zero)

        var instruction = AVVideoCompositionInstruction.Configuration()
        instruction.timeRange = CMTimeRange(start: .zero, duration: duration)
        instruction.layerInstructions = [AVVideoCompositionLayerInstruction(configuration: layer)]
        instruction.backgroundColor = format == .proRes4444
            ? CGColor(red: 0, green: 0, blue: 0, alpha: 0)
            : CGColor(srgbRed: background.red, green: background.green, blue: background.blue, alpha: 1)

        var composition = AVVideoComposition.Configuration()
        composition.renderSize = size
        composition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(fps))
        composition.instructions = [AVVideoCompositionInstruction(configuration: instruction)]
        return AVVideoComposition(configuration: composition)
    }

    private static func videoSettings(size: CGSize, fps: Int, format: Format) -> [String: Any] {
        switch format {
        case .h264:
            // Level 4.0 stops at 30 frames a second for a frame this big, so a faster video gets the level it needs.
            let isFast = fps > 30

            return [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(size.width),
                AVVideoHeightKey: Int(size.height),
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: isFast ? 18_000_000 : 11_000_000,
                    AVVideoProfileLevelKey: isFast ? AVVideoProfileLevelH264HighAutoLevel : AVVideoProfileLevelH264High40,
                    AVVideoExpectedSourceFrameRateKey: fps,
                    AVVideoMaxKeyFrameIntervalKey: fps
                ]
            ]

        case .proRes4444:
            return [
                AVVideoCodecKey: AVVideoCodecType.proRes4444,
                AVVideoWidthKey: Int(size.width),
                AVVideoHeightKey: Int(size.height)
            ]
        }
    }
}

/// A silent stereo track (AAC, 256 kbps, 48 kHz, as App Store Connect asks for), written in step with a video.
private final class SilentAudio {
    static let sampleRate = 48_000
    static let channels = 2

    /// Samples in each piece written.
    static let pieceLength = 1024

    let input: AVAssetWriterInput

    /// How many samples have been written.
    private var written = 0
    private var isFinished = false

    init() {
        self.input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVNumberOfChannelsKey: Self.channels,
            AVSampleRateKey: Self.sampleRate,
            AVEncoderBitRateKey: 256_000
        ])
        self.input.expectsMediaDataInRealTime = false
    }

    /// Writes silence up to `seconds` into the video.
    func append(until seconds: Double, writer: AVAssetWriter, url: URL) async throws {
        let end = Int(seconds * Double(Self.sampleRate))

        while self.written < end {
            try await writer.waitUntilReady(input: self.input, url: url)
            let count = min(Self.pieceLength, end - self.written)

            guard let piece = Self.silence(samples: count, at: self.written), self.input.append(piece) else {
                throw VideoError.writeFailed(url, writer.error)
            }

            self.written += count
        }
    }

    /// Marks the sound finished once it's written up to `seconds`, the video's end.
    func finishIfWritten(until seconds: Double) {
        if self.isFinished || self.written < Int(seconds * Double(Self.sampleRate)) {
            return
        }

        self.input.markAsFinished()
        self.isFinished = true
    }

    /// Writes silence up to `seconds` for as long as the writer takes it, without waiting. Returns whether any
    /// was written.
    @discardableResult
    func appendWhileReady(until seconds: Double, writer: AVAssetWriter, url: URL) throws -> Bool {
        let end = Int(seconds * Double(Self.sampleRate))
        var wrote = false

        while self.written < end && self.input.isReadyForMoreMediaData {
            let count = min(Self.pieceLength, end - self.written)

            guard let piece = Self.silence(samples: count, at: self.written), self.input.append(piece) else {
                throw VideoError.writeFailed(url, writer.error)
            }

            self.written += count
            wrote = true
        }

        return wrote
    }

    /// `samples` of 16-bit stereo silence, starting `start` samples in.
    private static func silence(samples: Int, at start: Int) -> CMSampleBuffer? {
        var description = AudioStreamBasicDescription(
            mSampleRate: Float64(Self.sampleRate), mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            mBytesPerPacket: UInt32(2 * Self.channels), mFramesPerPacket: 1, mBytesPerFrame: UInt32(2 * Self.channels),
            mChannelsPerFrame: UInt32(Self.channels), mBitsPerChannel: 16, mReserved: 0)
        var format: CMAudioFormatDescription?

        guard CMAudioFormatDescriptionCreate(allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0,
                                             magicCookie: nil, extensions: nil, formatDescriptionOut: &format) == noErr, let format else {
            return nil
        }

        let length = samples * 2 * Self.channels
        var block: CMBlockBuffer?

        guard CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: length, blockAllocator: nil,
                                                 customBlockSource: nil, offsetToData: 0, dataLength: length,
                                                 flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr,
              let block, CMBlockBufferFillDataBytes(with: 0, blockBuffer: block, offsetIntoDestination: 0, dataLength: length) == noErr else {
            return nil
        }

        var buffer: CMSampleBuffer?
        let time = CMTime(value: CMTimeValue(start), timescale: CMTimeScale(Self.sampleRate))

        guard CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: format,
                                                                   sampleCount: samples, presentationTimeStamp: time,
                                                                   packetDescriptions: nil, sampleBufferOut: &buffer) == noErr else {
            return nil
        }

        return buffer
    }
}
