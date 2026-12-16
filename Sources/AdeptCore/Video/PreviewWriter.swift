//
//  PreviewWriter.swift
//  Adept
//
//  Created on 12/15/26.
//

import AVFoundation
import CoreVideo

/// Writes `preview.mp4`: the indicators drawn over the footage, for checking timing.
public enum PreviewWriter {

    /// - Parameter progress: called after each frame with (seconds done, total seconds).
    @concurrent
    public static func write(overlay: TouchOverlay, over recording: URL, fps: Int = 30, to url: URL,
                             renderer: TouchRenderer, progress: ((Double, Double) -> Void)? = nil) async throws {
        let info = try await VideoInfo.load(url: recording)
        let asset = AVURLAsset(url: recording)

        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw VideoError.noVideoTrack(recording)
        }

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ])
        reader.add(output)

        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: info.width,
            AVVideoHeightKey: info.height
        ]
        let writer = try FrameWriter(url: url, fileType: .mp4, settings: settings, width: info.width, height: info.height)
        try writer.start()

        guard reader.startReading() else {
            throw VideoError.readFailed(recording, reader.error)
        }

        // The simulator records only when the screen changes, so its frames can be seconds
        // apart. The preview is written at a steady frame rate instead: each output frame
        // shows the latest screen frame at that moment, with the touches drawn for that exact
        // moment, so they animate even while the screen holds still.
        let total = Int((info.duration * Double(fps)).rounded(.up))
        var upcoming = output.copyNextSampleBuffer()

        // Before the first frame's timestamp, the first frame is shown.
        var footage = upcoming.flatMap { sample in
            return CMSampleBufferGetImageBuffer(sample)
        }

        for index in 0..<total {
            let time = Double(index) / Double(fps)

            while let sample = upcoming, CMSampleBufferGetPresentationTimeStamp(sample).seconds <= time {
                if let image = CMSampleBufferGetImageBuffer(sample) {
                    footage = image
                }

                upcoming = output.copyNextSampleBuffer()
            }

            guard let footage else {
                continue
            }

            let frame = try writer.makeBuffer()
            try renderer.render(shapes: overlay.shapes(at: time), over: footage, into: frame)
            try await writer.append(buffer: frame, at: CMTime(value: CMTimeValue(index), timescale: CMTimeScale(fps)))
            progress?(time, info.duration)
        }

        if reader.status == .failed {
            throw VideoError.readFailed(recording, reader.error)
        }

        try await writer.finish()
    }
}
