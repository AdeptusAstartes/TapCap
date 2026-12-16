//
//  OverlayWriter.swift
//  Adept
//
//  Created on 12/15/26.
//

import AVFoundation
import CoreVideo
import VideoToolbox

/// Writes the touch overlay (`touch-overlay.mov`): only the indicators, as ProRes 4444 with alpha, for a layer above the
/// footage in Final Cut.
public enum OverlayWriter {

    /// - Parameters:
    ///   - recording: the recording, read only when the style has effects that bend the app: the
    ///     overlay then carries the bent copy of the app's pixels under each touch.
    ///   - progress: called after each frame with (frames done, total frames).
    @concurrent
    public static func write(overlay: TouchOverlay, size: VideoInfo, fps: Int = 30, to url: URL, recording: URL? = nil,
                             renderer: TouchRenderer, progress: ((Int, Int) -> Void)? = nil) async throws {

        // The alpha mode is tagged in the file, so editors know the colors are premultiplied
        // (what the renderer draws) and don't darken or brighten the edges.
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.proRes4444,
            AVVideoWidthKey: size.width,
            AVVideoHeightKey: size.height,
            AVVideoCompressionPropertiesKey: [
                kVTCompressionPropertyKey_AlphaChannelMode as String: kVTAlphaChannelMode_PremultipliedAlpha as String
            ]
        ]

        let writer = try FrameWriter(url: url, fileType: .mov, settings: size.tagged(settings: settings), width: size.width, height: size.height)
        try writer.start()

        // Frames with no touches all reuse one cleared buffer.
        let empty = try writer.makeBuffer()
        try renderer.render(frame: TouchFrame(), into: empty, clear: true)
        markPremultiplied(buffer: empty)

        let total = Int((size.duration * Double(fps)).rounded(.up))
        var footage: FootageReader?

        if let recording, overlay.drawer.style.bendsTheApp {
            footage = try await FootageReader(url: recording)
        }

        for frame in 0..<total {
            let time = Double(frame) / Double(fps)
            let touches = overlay.frame(at: time)
            let screen = footage?.frame(at: time)
            var buffer = empty

            if !touches.isEmpty {
                buffer = try writer.makeBuffer()
                try renderer.render(frame: touches, into: buffer, clear: true, footage: screen)
                markPremultiplied(buffer: buffer)
            }

            try await writer.append(buffer: buffer, at: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps)))
            progress?(frame + 1, total)
        }

        try footage?.checkForFailure()
        try await writer.finish()
    }

    private static func markPremultiplied(buffer: CVPixelBuffer) {
        CVBufferSetAttachment(buffer, kCVImageBufferAlphaChannelModeKey, kCVImageBufferAlphaChannelMode_PremultipliedAlpha, .shouldPropagate)
    }
}
