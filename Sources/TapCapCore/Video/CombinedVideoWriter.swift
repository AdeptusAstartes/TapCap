//
//  CombinedVideoWriter.swift
//  TapCap
//
//  Created on 12/15/26.
//

import AVFoundation
import CoreVideo

/// Writes the combined video (`combined.mp4`): the indicators drawn over the footage.
public enum CombinedVideoWriter {

    /// - Parameters:
    ///   - clicks: the clicks to hear in it; nil leaves its sound silent.
    ///   - progress: called after each frame with (seconds done, total seconds).
    @concurrent
    public static func write(overlay: TouchOverlay, over recording: URL, fps: Int = 30, to url: URL,
                             renderer: TouchRenderer, clicks: ClickTrack? = nil, progress: ((Double, Double) -> Void)? = nil) async throws {
        let info = try await VideoInfo.load(url: recording)
        let footage = try await FootageReader(url: recording)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: info.width,
            AVVideoHeightKey: info.height
        ]
        let writer = try FrameWriter(url: url, fileType: .mp4, settings: settings, info: info, sound: SoundTrack(clicks: clicks))
        try writer.start()

        // Written at a steady frame rate: each output frame shows the latest screen frame at that
        // moment, with the touches drawn for that exact moment, so they animate even while the
        // screen holds still.
        let total = Int((info.duration * Double(fps)).rounded(.up))

        for index in 0..<total {
            let time = Double(index) / Double(fps)

            guard let screen = footage.frame(at: time) else {
                continue
            }

            let frame = try writer.makeBuffer()
            try renderer.render(frame: overlay.frame(at: time), over: screen, into: frame)
            try await writer.append(buffer: frame, at: CMTime(value: CMTimeValue(index), timescale: CMTimeScale(fps)))
            progress?(time, info.duration)
        }

        try footage.checkForFailure()
        try await writer.finish()
    }
}
