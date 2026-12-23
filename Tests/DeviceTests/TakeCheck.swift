//
//  TakeCheck.swift
//  TapCap
//
//  Created on 12/17/26.
//

import AVFoundation
import Foundation
import Testing
@testable import TapCapCore

/// Records a take the way the app and the command do, and checks it against what the app was touched with.
enum TakeCheck {

    /// How far off a touch may be: in pixels (about 1.5 points on a phone, too little to see), and in seconds.
    static let distance = 5.0
    static let time = 0.06

    /// Records a take and returns it with the touches the app got.
    ///
    /// - Parameter during: what to do once recording has started, for takes made by hand. The take stops after it.
    static func record(settings: TapCapSettings, device: any Device, log: AppTouchLog,
                       during: (@Sendable () async throws -> Void)? = nil) async throws -> (take: Take, expected: [Touch]) {
        let folder = TestDevices.takesFolder.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var settings = settings
        settings.takesFolder = folder.path
        let session = TakeSession(file: TapCapFile(url: folder.appendingPathComponent("test.tapcap.json"), settings: settings), device: device)

        let take = try await session.run(renderer: try TouchRenderer()) { event in
            switch event {
            case .recordingStarted:
                guard let during else {
                    return
                }

                Task {
                    do {
                        try await during()
                    } catch {
                        Issue.record(error)
                    }

                    session.stop()
                }

            case .warning(let text):
                Issue.record("The take warned: \(text)")

            default:
                break
            }
        }

        return (take, await log.finish(recordingStart: take.record.recordingStart, scale: take.record.scale))
    }

    /// Checks that a take has exactly the touches the app got, each in the right place at the right time.
    ///
    /// - Parameter counts: how many of each kind the test makes, so an app that logged nothing can't pass.
    static func check(take: Take, expected: [Touch], counts: [Touch.Kind: Int]) {
        let found = Dictionary(grouping: expected, by: \.kind).mapValues(\.count)
        #expect(found == counts, "The app wasn't touched as planned")

        var left = take.record.touches

        for touch in expected {
            guard let index = left.indices.min(by: { first, second in
                return Self.difference(touch: left[first], expected: touch) < Self.difference(touch: left[second], expected: touch)
            }), Self.difference(touch: left[index], expected: touch) < 10 else {
                Issue.record("TapCap missed a \(touch.kind) at \(touch.start) s, from \(touch.from)")
                continue
            }

            let match = left.remove(at: index)
            #expect(match.kind == touch.kind)
            #expect(Self.distance(from: match.from, to: touch.from) <= Self.distance, "Where the \(touch.kind) at \(touch.start) s starts")
            #expect(Self.distance(from: match.to, to: touch.to) <= Self.distance, "Where the \(touch.kind) at \(touch.start) s ends")
            #expect(abs(match.start - touch.start) <= Self.time, "When the \(touch.kind) at \(touch.start) s starts")
            #expect(abs(match.move - touch.move) <= Self.time, "How long the \(touch.kind) at \(touch.start) s lasts")
        }

        for touch in left {
            Issue.record("TapCap has a \(touch.kind) at \(touch.start) s the app didn't get, from \(touch.from)")
        }
    }

    /// Checks that the overlay has something drawn where each touch is, and that the recording is the
    /// device's full size. The overlay is transparent apart from the touches, so a light indicator over a
    /// light part of the app still shows.
    static func checkDrawing(take: Take, display: DeviceDisplay) async throws {
        let info = try await VideoInfo.load(url: take.recordingURL)
        #expect(info.width == Int(display.width) && info.height == Int(display.height))

        let overlay = FrameReader(url: take.touchOverlayURL)

        for touch in take.record.touches {
            var opacity: UInt8 = 0

            // An indicator takes a moment to appear, and a fast swipe has moved on by then.
            for delay in [0.03, 0.06, 0.1, 0.15] where touch.start + delay < info.duration {
                let pixels = try await overlay.pixels(around: Self.point(touch: touch, after: delay), time: touch.start + delay)
                opacity = max(opacity, stride(from: 3, to: pixels.count, by: 4).map { index in
                    return pixels[index]
                }.max() ?? 0)
            }

            #expect(opacity > 100, "Nothing is drawn for the \(touch.kind) at \(touch.start) s, at \(touch.from), in \(take.folder.path)")
        }
    }

    /// Checks that the recording starts with the app open, not with the home screen or the app's launch screen: its
    /// first frame looks like the one just before the first touch, when the app has been waiting on that screen.
    static func checkStart(take: Take) async throws {
        let firstTouch = try #require(take.record.touches.map(\.start).min(), "The take has no touches")
        let recording = FrameReader(url: take.recordingURL)
        let first = try await recording.thumbnail(time: 0)
        let settled = try await recording.thumbnail(time: max(firstTouch - 0.05, 0))

        let different = zip(first, settled).filter { one, other in
            return abs(Int(one) - Int(other)) > 40
        }.count

        // A clock that ticks changes far less than this, and even a plain launch screen lacks the big heart button.
        #expect(Double(different) / Double(first.count) < 0.01, "The recording in \(take.folder.path) doesn't start with the app open")
    }

    /// Where the finger is a moment after a touch starts: along its path, or straight from start to end.
    private static func point(touch: Touch, after time: Double) -> VideoPoint {
        if let path = touch.path, let last = path.last(where: { point in
            return point.time <= time
        }) {
            return last.point
        }

        let done = touch.move > 0 ? min(time / touch.move, 1) : 0
        return VideoPoint(x: touch.from.x + (touch.to.x - touch.from.x) * done, y: touch.from.y + (touch.to.y - touch.from.y) * done)
    }

    /// How different two touches are: a second apart counts as much as 100 pixels, so a missed touch isn't
    /// taken for another one in the same place.
    private static func difference(touch: Touch, expected: Touch) -> Double {
        return abs(touch.start - expected.start) * 100 + Self.distance(from: touch.from, to: expected.from)
    }

    private static func distance(from first: VideoPoint, to second: VideoPoint) -> Double {
        return hypot(first.x - second.x, first.y - second.y)
    }
}

/// Reads parts of a video's frames, as they're stored.
private struct FrameReader {
    let url: URL

    /// The pixels in a square around a point, as RGBA bytes.
    func pixels(around point: VideoPoint, time: Double) async throws -> [UInt8] {
        let image = try await self.image(time: time)
        let side = 120

        // Core Graphics counts up from the bottom, and the touch goes in the middle.
        return Self.bytes(of: image, width: side, height: side,
                          drawnIn: CGRect(x: Double(side) / 2 - point.x, y: Double(side) / 2 - (Double(image.height) - point.y),
                                          width: Double(image.width), height: Double(image.height)))
    }

    /// The whole frame, small, as RGBA bytes.
    func thumbnail(time: Double) async throws -> [UInt8] {
        let width = 60
        let height = 120
        return Self.bytes(of: try await self.image(time: time), width: width, height: height, drawnIn: CGRect(x: 0, y: 0, width: width, height: height))
    }

    private func image(time: Double) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: self.url))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return try await generator.image(at: CMTime(seconds: time, preferredTimescale: 90_000)).image
    }

    private static func bytes(of image: CGImage, width: Int, height: Int, drawnIn rect: CGRect) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: rect)
        return bytes
    }
}
