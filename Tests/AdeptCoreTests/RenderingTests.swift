//
//  RenderingTests.swift
//  Adept
//
//  Created on 12/15/26.
//

import AVFoundation
import CoreVideo
import Foundation
import Testing
@testable import AdeptCore

/// Reads and writes BGRA pixels in tests.
enum Pixels {

    static func makeBuffer(width: Int, height: Int, gray: UInt8? = nil) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let attributes = [
            kCVPixelBufferMetalCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [String: Any]()
        ] as CFDictionary
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes, &buffer)
        let pixelBuffer = try #require(buffer)

        if let gray {
            CVPixelBufferLockBaseAddress(pixelBuffer, [])
            let rowBytes = CVPixelBufferGetBytesPerRow(pixelBuffer)
            let base = CVPixelBufferGetBaseAddress(pixelBuffer)!.assumingMemoryBound(to: UInt8.self)

            for y in 0..<height {
                for x in 0..<width {
                    let pixel = base + y * rowBytes + x * 4
                    pixel[0] = gray
                    pixel[1] = gray
                    pixel[2] = gray
                    pixel[3] = 255
                }
            }

            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
        }

        return pixelBuffer
    }

    /// (blue, green, red, alpha) at a pixel.
    static func read(buffer: CVPixelBuffer, x: Int, y: Int) -> SIMD4<Int> {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let pixel = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self) + y * rowBytes + x * 4
        let value = SIMD4<Int>(Int(pixel[0]), Int(pixel[1]), Int(pixel[2]), Int(pixel[3]))
        CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
        return value
    }

    /// Every frame of a video, decoded to BGRA, with its time.
    static func frames(of url: URL) async throws -> [(time: Double, buffer: CVPixelBuffer)] {
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        reader.add(output)
        reader.startReading()

        var frames: [(time: Double, buffer: CVPixelBuffer)] = []

        while let sample = output.copyNextSampleBuffer() {
            if let buffer = CMSampleBufferGetImageBuffer(sample) {
                frames.append((CMSampleBufferGetPresentationTimeStamp(sample).seconds, buffer))
            }
        }

        return frames
    }
}

@Suite(.serialized)
struct RenderingTests {
    let renderer: TouchRenderer

    // A tap in the middle of a 256 × 256 frame, held full size and opaque from 0.08 s to 0.2 s.
    let overlay = TouchOverlay(touches: [Touch(kind: .tap, start: 0, from: VideoPoint(x: 128, y: 128), to: VideoPoint(x: 128, y: 128), move: 0)])

    init() throws {
        renderer = try TouchRenderer()
    }

    var temporaryFolder: URL {
        get throws {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("AdeptTests-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
    }

    @Test func drawsTheFillAndOutlinePremultiplied() throws {
        let buffer = try Pixels.makeBuffer(width: 256, height: 256)
        try renderer.render(shapes: overlay.shapes(at: 0.15), into: buffer, clear: true)

        // Fill: white at 95/255, premultiplied, so every channel is 95.
        #expect(Pixels.read(buffer: buffer, x: 128, y: 128) == SIMD4<Int>(95, 95, 95, 95))

        // Outline: 5 px wide just inside radius 58.5, white at 235/255.
        #expect(Pixels.read(buffer: buffer, x: 128 + 56, y: 128) == SIMD4<Int>(235, 235, 235, 235))

        // Outside the circle: transparent (the ripple at this moment is further out).
        #expect(Pixels.read(buffer: buffer, x: 128 + 62, y: 128).w < 100)
        #expect(Pixels.read(buffer: buffer, x: 2, y: 2) == SIMD4<Int>(0, 0, 0, 0))
    }

    @Test func overlayKeepsItsAlphaThroughProRes() async throws {
        let url = try temporaryFolder.appendingPathComponent("touches.mov")
        try await OverlayWriter.write(overlay: overlay, size: VideoInfo(width: 256, height: 256, duration: 1), to: url, renderer: renderer)

        let frames = try await Pixels.frames(of: url)
        #expect(frames.count == 30)

        // Frame 4 is 0.133 s: held, full size. ProRes 4444 is near-lossless, so allow a little error.
        let center = Pixels.read(buffer: frames[4].buffer, x: 128, y: 128)
        let outline = Pixels.read(buffer: frames[4].buffer, x: 128 + 56, y: 128)
        #expect(abs(center.w - 95) <= 2 && abs(center.x - 95) <= 3)
        #expect(abs(outline.w - 235) <= 2 && abs(outline.x - 235) <= 3)

        // After the tap (0.5 s): nothing left.
        #expect(Pixels.read(buffer: frames[20].buffer, x: 128, y: 128).w == 0)
    }

    @Test func overlayIsTaggedPremultiplied() async throws {
        let url = try temporaryFolder.appendingPathComponent("touches.mov")
        try await OverlayWriter.write(overlay: overlay, size: VideoInfo(width: 256, height: 256, duration: 0.2), to: url, renderer: renderer)

        let track = try #require(try await AVURLAsset(url: url).loadTracks(withMediaType: .video).first)
        let format = try #require(try await track.load(.formatDescriptions).first)
        let mode = CMFormatDescriptionGetExtension(format, extensionKey: kCMFormatDescriptionExtension_AlphaChannelMode) as? String

        #expect(CMFormatDescriptionGetMediaSubType(format) == kCMVideoCodecType_AppleProRes4444)
        #expect(mode == (kCMFormatDescriptionAlphaChannelMode_PremultipliedAlpha as String))
    }

    @Test func previewDrawsOverTheFootage() async throws {
        let folder = try temporaryFolder

        // Footage: one second of mid-gray at 30 fps.
        let recording = folder.appendingPathComponent("recording.mov")
        let footage = try FrameWriter(url: recording, fileType: .mov, settings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 256, AVVideoHeightKey: 256
        ], width: 256, height: 256)
        try footage.start()
        let gray = try Pixels.makeBuffer(width: 256, height: 256, gray: 128)

        for frame in 0..<30 {
            try await footage.append(buffer: gray, at: CMTime(value: CMTimeValue(frame), timescale: 30))
        }

        try await footage.finish()

        let preview = folder.appendingPathComponent("preview.mp4")
        try await PreviewWriter.write(overlay: overlay, over: recording, to: preview, renderer: renderer)
        let frames = try await Pixels.frames(of: preview)
        #expect(frames.count == 30)

        // The outline over gray is much brighter than the gray; the corner is untouched.
        #expect(Pixels.read(buffer: frames[4].buffer, x: 128 + 56, y: 128).y > 200)
        #expect(abs(Pixels.read(buffer: frames[4].buffer, x: 4, y: 4).y - 128) <= 6)
    }
}
