//
//  PreviewVideoWriter.swift
//  TapCap
//
//  Created on 12/20/26.
//

import AVFoundation
import CoreVideo
import ImageIO
import UniformTypeIdentifiers

/// Writes a style preview as a video, like the app's Touch Preview: gestures one after another on a black
/// stage, ending where it started so it loops. A style with a distortion is shown over a stand-in app
/// screen, as in the app, since a plain background has nothing to bend. Used for the showcase clips, with a
/// still of each for where videos don't play (GitHub's README).
public enum PreviewVideoWriter {

    /// - Parameter still: where to write a PNG of the first gesture at its fullest, if anywhere.
    @concurrent
    public static func write(style: TouchStyle, gestures: [PreviewGesture], fps: Int = 60, to url: URL,
                             still: URL? = nil, renderer: TouchRenderer) async throws {
        let size = PreviewGesture.canvasSize
        let (overlay, duration) = PreviewGesture.sequence(gestures: gestures, style: style)
        let stage = style.hasDistortion
            ? try FrameMaker.makePatternFrame(width: size, height: size, gray: 0)
            : try FrameMaker.makeSolidFrame(width: size, height: size, gray: 0)
        let info = VideoInfo(width: size, height: size, duration: duration)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: size,
            AVVideoHeightKey: size
        ]
        let writer = try FrameWriter(url: url, fileType: .mp4, settings: settings, info: info)
        try writer.start()

        // The last frame is just before the loop's end, so playing it again starts cleanly at the beginning.
        let total = Int((duration * Double(fps)).rounded())

        // The still is the moment in the first gesture when the touch changes the most of the stage.
        let firstEnd = overlay.touches.first.map { touch in
            return overlay.composer.endTime(of: touch)
        } ?? 0
        var stillTime = 0.0
        var stillCoverage = -1

        for index in 0..<total {
            let time = Double(index) / Double(fps)
            let frame = try writer.makeBuffer()
            try renderer.render(frame: overlay.frame(at: time), over: stage, into: frame)

            if still != nil && time <= firstEnd {
                let coverage = self.changedPixels(frame: frame, stage: stage)

                if coverage > stillCoverage {
                    stillCoverage = coverage
                    stillTime = time
                }
            }

            try await writer.append(buffer: frame, at: CMTime(value: CMTimeValue(index), timescale: CMTimeScale(fps)))
        }

        try await writer.finish()

        if let still {
            let frame = try FrameMaker.makeFrame(width: size, height: size)
            try renderer.render(frame: overlay.frame(at: stillTime), over: stage, into: frame)
            try self.writePNG(frame: frame, to: still)
        }
    }

    /// How many pixels (every other one, each way) differ clearly from the stage.
    private static func changedPixels(frame: CVPixelBuffer, stage: CVPixelBuffer) -> Int {
        CVPixelBufferLockBaseAddress(frame, .readOnly)
        CVPixelBufferLockBaseAddress(stage, .readOnly)

        defer {
            CVPixelBufferUnlockBaseAddress(frame, .readOnly)
            CVPixelBufferUnlockBaseAddress(stage, .readOnly)
        }

        guard let frameBase = CVPixelBufferGetBaseAddress(frame), let stageBase = CVPixelBufferGetBaseAddress(stage) else {
            return 0
        }

        let frameRow = CVPixelBufferGetBytesPerRow(frame)
        let stageRow = CVPixelBufferGetBytesPerRow(stage)
        let frameBytes = frameBase.assumingMemoryBound(to: UInt8.self)
        let stageBytes = stageBase.assumingMemoryBound(to: UInt8.self)
        var changed = 0

        for y in stride(from: 0, to: CVPixelBufferGetHeight(frame), by: 2) {
            for x in stride(from: 0, to: CVPixelBufferGetWidth(frame), by: 2) {
                for channel in 0..<3 {
                    let difference = abs(Int(frameBytes[y * frameRow + x * 4 + channel]) - Int(stageBytes[y * stageRow + x * 4 + channel]))

                    if difference > 24 {
                        changed += 1
                        break
                    }
                }
            }
        }

        return changed
    }

    private static func writePNG(frame: CVPixelBuffer, to url: URL) throws {
        CVPixelBufferLockBaseAddress(frame, .readOnly)

        defer {
            CVPixelBufferUnlockBaseAddress(frame, .readOnly)
        }

        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(frame), width: CVPixelBufferGetWidth(frame),
                                      height: CVPixelBufferGetHeight(frame), bitsPerComponent: 8,
                                      bytesPerRow: CVPixelBufferGetBytesPerRow(frame), space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: bitmapInfo),
              let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw VideoError.writeFailed(url, nil)
        }

        CGImageDestinationAddImage(destination, image, nil)

        guard CGImageDestinationFinalize(destination) else {
            throw VideoError.writeFailed(url, nil)
        }
    }
}
