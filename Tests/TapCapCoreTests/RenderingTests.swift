//
//  RenderingTests.swift
//  TapCap
//
//  Created on 12/15/26.
//

import AVFoundation
import CoreVideo
import Foundation
import Testing
@testable import TapCapCore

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
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("TapCapTests-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
    }

    @Test func drawsTheFillAndOutlinePremultiplied() throws {
        let buffer = try Pixels.makeBuffer(width: 256, height: 256)
        try renderer.render(frame: overlay.frame(at: 0.15), into: buffer, clear: true)

        // Fill: white at 95/255, premultiplied, so every channel is 95.
        #expect(Pixels.read(buffer: buffer, x: 128, y: 128) == SIMD4<Int>(95, 95, 95, 95))

        // Outline: 5 px wide just inside radius 58.5, white at 235/255.
        #expect(Pixels.read(buffer: buffer, x: 128 + 56, y: 128) == SIMD4<Int>(235, 235, 235, 235))

        // Outside the circle: transparent (the pulse at this moment is further out).
        #expect(Pixels.read(buffer: buffer, x: 128 + 62, y: 128).w < 100)
        #expect(Pixels.read(buffer: buffer, x: 2, y: 2) == SIMD4<Int>(0, 0, 0, 0))
    }

    @Test func neonRingIsWhiteHotInTheMiddleAndBlooms() throws {
        let outline = try #require(TouchStyle.presets(kind: .ring).first { preset in
            return preset.name == "Outline Burst"
        })
        var style = outline.tuned(effect: .neon, on: true)
        style.color = "#FF0000"
        let lit = TouchOverlay(touches: self.overlay.touches, style: style)
        let buffer = try Pixels.makeBuffer(width: 256, height: 256)
        try renderer.render(frame: lit.frame(at: 0.15), into: buffer, clear: true)

        // The tube's middle (radius about 54) runs toward white, so red picks up green.
        let middle = Pixels.read(buffer: buffer, x: 128 + 54, y: 128)
        #expect(middle.w > 240)
        #expect(middle.y > 60)

        // Past the tube's edge, red light blooms out and fades, still premultiplied (no
        // channel above alpha).
        let near = Pixels.read(buffer: buffer, x: 128 + 64, y: 128)
        let far = Pixels.read(buffer: buffer, x: 128 + 76, y: 128)
        #expect(near.w > 20)
        #expect(near.w > far.w)
        #expect(near.x <= near.w)
        #expect(near.y <= near.w)
    }

    @Test func radiantDiscIsWhiteHotInTheMiddle() throws {
        var style = TouchStyle.presets(kind: .disc)[1].tuned(effect: .radiant, on: true)
        style.color = "#0000FF"
        let lit = TouchOverlay(touches: self.overlay.touches, style: style)
        let buffer = try Pixels.makeBuffer(width: 256, height: 256)
        try renderer.render(frame: lit.frame(at: 0.3), into: buffer, clear: true)

        // Blue light, running white in the middle: red and green climb toward the center.
        let middle = Pixels.read(buffer: buffer, x: 128, y: 128)
        let out = Pixels.read(buffer: buffer, x: 128 + 40, y: 128)
        #expect(middle.w > out.w)
        #expect(middle.y > out.y)
        #expect(middle.y <= middle.w)
    }

    @Test func glassRedrawsTheFootageOnlyWhenItHasIt() throws {
        let outline = try #require(TouchStyle.presets(kind: .ring).first { preset in
            return preset.name == "Outline Burst"
        })
        let glass = TouchOverlay(touches: self.overlay.touches, style: outline.tuned(effect: .glass, on: true))
        let footage = try Pixels.makeBuffer(width: 256, height: 256, gray: 100)

        // With the footage: an opaque copy of it inside the ring.
        let withFootage = try Pixels.makeBuffer(width: 256, height: 256)
        try renderer.render(frame: glass.frame(at: 0.15), into: withFootage, clear: true, footage: footage)
        let middle = Pixels.read(buffer: withFootage, x: 128, y: 128)
        #expect(middle.w == 255)
        #expect(abs(middle.y - 100) <= 2)

        // Without it (nothing to bend), the lens is left out.
        let without = try Pixels.makeBuffer(width: 256, height: 256)
        try renderer.render(frame: glass.frame(at: 0.15), into: without, clear: true)
        #expect(Pixels.read(buffer: without, x: 128, y: 128).w == 0)
    }

    @Test func eachDistortionMovesTheFootage() throws {
        let size = 400

        // A diagonal gradient, so moving any pixel changes it.
        let footage = try Pixels.makeBuffer(width: size, height: size)
        CVPixelBufferLockBaseAddress(footage, [])
        let rowBytes = CVPixelBufferGetBytesPerRow(footage)
        let base = CVPixelBufferGetBaseAddress(footage)!.assumingMemoryBound(to: UInt8.self)

        for y in 0..<size {
            for x in 0..<size {
                let pixel = base + y * rowBytes + x * 4
                pixel[0] = UInt8(x * 255 / size)
                pixel[1] = UInt8(y * 255 / size)
                pixel[2] = UInt8((x + y) * 127 / size)
                pixel[3] = 255
            }
        }

        CVPixelBufferUnlockBaseAddress(footage, [])

        let tap = Touch(kind: .tap, start: 0, from: VideoPoint(x: 200, y: 200), to: VideoPoint(x: 200, y: 200), move: 0)
        let swipe = Touch(kind: .swipe, start: 0, from: VideoPoint(x: 200, y: 330), to: VideoPoint(x: 200, y: 70), move: 0.4)
        let outline = try #require(TouchStyle.presets(kind: .ring).first { preset in
            return preset.name == "Outline Burst"
        })
        let cases: [(Effect, Touch, Double)] = [(.dent, tap, 0.15), (.shockwave, tap, 0.03), (.glitch, tap, 0.05), (.smear, swipe, 0.3)]

        for (effect, touch, time) in cases {
            var style = outline.tuned(effect: effect, on: true)
            style.outlineOpacity = 0
            style.pulse.enabled = false
            style.trail.kind = .none
            let frame = TouchOverlay(touches: [touch], style: style).frame(at: time)
            let output = try Pixels.makeBuffer(width: size, height: size)
            try renderer.render(frame: frame, over: footage, into: output)
            var moved = 0

            for y in stride(from: 0, to: size, by: 4) {
                for x in stride(from: 0, to: size, by: 4) {
                    let before = Pixels.read(buffer: footage, x: x, y: y)
                    let after = Pixels.read(buffer: output, x: x, y: y)

                    if abs(before.x - after.x) + abs(before.y - after.y) + abs(before.z - after.z) > 6 {
                        moved += 1
                    }
                }
            }

            #expect(moved > 30, "\(effect) moved \(moved) sampled pixels")
        }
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
        ], info: VideoInfo(width: 256, height: 256, duration: 1))
        try footage.start()
        let gray = try Pixels.makeBuffer(width: 256, height: 256, gray: 128)

        for frame in 0..<30 {
            try await footage.append(buffer: gray, at: CMTime(value: CMTimeValue(frame), timescale: 30))
        }

        try await footage.finish()

        let preview = folder.appendingPathComponent("preview.mp4")
        try await CombinedVideoWriter.write(overlay: overlay, over: recording, to: preview, renderer: renderer)
        let frames = try await Pixels.frames(of: preview)
        #expect(frames.count == 30)

        // The outline over gray is much brighter than the gray; the corner is untouched.
        #expect(Pixels.read(buffer: frames[4].buffer, x: 128 + 56, y: 128).y > 200)
        #expect(abs(Pixels.read(buffer: frames[4].buffer, x: 4, y: 4).y - 128) <= 6)
    }

    @Test func bothVideosAreTurnedLikeALandscapeRecording() async throws {
        let folder = try temporaryFolder

        // The simulator stores a landscape take portrait, marked turned a quarter.
        let turned = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: 256)
        let recording = folder.appendingPathComponent("recording.mov")
        let footage = try FrameWriter(url: recording, fileType: .mov, settings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 256, AVVideoHeightKey: 256
        ], info: VideoInfo(width: 256, height: 256, duration: 1, transform: turned))
        try footage.start()
        let gray = try Pixels.makeBuffer(width: 256, height: 256, gray: 128)

        for frame in 0..<6 {
            try await footage.append(buffer: gray, at: CMTime(value: CMTimeValue(frame), timescale: 30))
        }

        try await footage.finish()

        let info = try await VideoInfo.load(url: recording)
        #expect(info.transform == turned)

        let overlayURL = folder.appendingPathComponent("touches.mov")
        let previewURL = folder.appendingPathComponent("preview.mp4")
        try await OverlayWriter.write(overlay: overlay, size: info, to: overlayURL, renderer: renderer)
        try await CombinedVideoWriter.write(overlay: overlay, over: recording, to: previewURL, renderer: renderer)

        for url in [overlayURL, previewURL] {
            let track = try #require(try await AVURLAsset(url: url).loadTracks(withMediaType: .video).first)
            #expect(try await track.load(.preferredTransform) == turned, "\(url.lastPathComponent)")
        }
    }
}
