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
        let audio = format == .h264 ? SoundTrack() : nil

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

            try await writer.waitUntilReady(video: video, sound: audio, duration: duration.seconds, url: url)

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
