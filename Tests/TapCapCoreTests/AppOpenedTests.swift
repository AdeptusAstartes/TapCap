//
//  AppOpenedTests.swift
//  TapCap
//
//  Created on 12/23/26.
//

import AVFoundation
import Foundation
import ImageIO
import Testing
@testable import TapCapCore

/// A take's video starts when one of these says the app was open.
struct AppOpenedTests {
    // Real lines from a simulator (iOS 27.2), and one like them from a test's own app, which doesn't count.
    @Test func theSimulatorSaysWhenTheAppIsOpen() throws {
        let log = """
            {"timestamp":"2026-12-23 12:59:33.195000-0500","eventMessage":"_updateDeferringRules(didUpdateContentState) sceneID:com.example.gestures-CFF0EEBF-AD60-4697-8081-29F7C393EA09 hasParent:YES contentState:ready hasRule:YES wantsRule:YES"}
            {"timestamp":"2026-12-23 13:04:45.100000-0500","eventMessage":"_updateDeferringRules(didUpdateContentState) sceneID:com.example.gestures.uitests.xctrunner-CFF0EEBF-AD60-4697-8081-29F7C393EA09 hasParent:YES contentState:ready hasRule:YES wantsRule:YES"}
            {"timestamp":"2026-12-23 13:04:45.900000-0500","eventMessage":"_updateDeferringRules(didUpdateContentState) outcome:(no change) sceneID:com.example.gestures-CFF0EEBF-AD60-4697-8081-29F7C393EA09"}
            {"timestamp":"2026-12-23 13:04:46.144734-0500","eventMessage":"_updateDeferringRules(didUpdateContentState) sceneID:com.example.gestures-CFF0EEBF-AD60-4697-8081-29F7C393EA09 hasParent:YES contentState:ready hasRule:YES wantsRule:YES"}
            {"count":4,"finished":1}
            """
        let start = try #require(RecapLog.date(timestamp: "2026-12-23 13:04:40.000000-0500"))
        let opened = try #require(AppOpenedLog.appOpened(log: log, after: start))

        #expect(abs(opened.timeIntervalSince(start) - 6.144734) < 0.001)
        #expect(AppOpenedLog.appOpened(log: log, after: opened) == nil)
    }

    // Real lines from an emulator (Android 17): seconds since it booted, then the first screen drawn.
    @Test func androidSaysWhenTheAppIsOpen() {
        let bootedAt = Date(timeIntervalSince1970: 1_798_000_000)
        let log = """
            --------- beginning of system
                20.100   655   676 I ActivityTaskManager: Displayed com.example.gestures/.MainActivity for user 0: +836ms
                49.055   655   951 I ActivityTaskManager: START u0 {flg=0x10000000 cmp=com.example.gestures/.MainActivity} with LAUNCH_MULTIPLE
                49.100   655   676 I ActivityTaskManager: Displayed com.example.gestures.test/androidx.test.core.app.InstrumentationActivityInvoker$EmptyActivity for user 0: +90ms
                49.887   655   676 I ActivityTaskManager: Displayed com.example.gestures/.MainActivity for user 0: +836ms
            """

        #expect(DisplayedLog.appOpened(log: log, bootedAt: bootedAt, after: bootedAt.addingTimeInterval(40)) == bootedAt.addingTimeInterval(49.887))
        #expect(DisplayedLog.appOpened(log: log, bootedAt: bootedAt, after: bootedAt.addingTimeInterval(50)) == nil)
    }

    /// The app's opening is left out until it has faded in, but never a touch, however soon after opening it comes.
    @Test func theOpeningIsLeftOutButNeverATouch() {
        let faded = 5 + TakeSession.openingFade
        let duringFade = 5 + TakeSession.openingFade / 2

        #expect(TakeSession.opening(appOpened: 5, firstTouch: 8, duration: 20) == faded)
        #expect(TakeSession.opening(appOpened: 5, firstTouch: duringFade, duration: 20) == duringFade)

        // Something was touched before the app opened, so its opening is part of the test.
        #expect(TakeSession.opening(appOpened: 5, firstTouch: 3, duration: 20) == nil)

        // With no touches, it's left out unless that's all there is: the take was stopped as the app opened.
        #expect(TakeSession.opening(appOpened: 5, firstTouch: nil, duration: 20) == faded)
        #expect(TakeSession.opening(appOpened: 5, firstTouch: nil, duration: duringFade) == nil)
    }

    /// Every picture after the cut keeps its place, or touches would be drawn at the wrong time. The frames are
    /// uneven, as the simulator records them (only when the screen changes), each a different gray. The cut is
    /// between two of them, where there's no frame to start from.
    @Test func cuttingTheStartKeepsEveryPictureInPlace() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")

        defer {
            try? FileManager.default.removeItem(at: url)
        }

        let grays: [(time: Double, gray: UInt8)] = [(0, 20), (0.1, 50), (0.7, 80), (3.5, 110), (3.55, 140), (4.9, 170), (5.9, 200)]
        try await self.writeVideo(to: url, frames: grays)
        let whole = try await VideoInfo.load(url: url)
        let cut = try await RecordingStart.cut(seconds: 2.2345, from: url)
        let shorter = try await VideoInfo.load(url: url)

        // To a 600th of a second, which is as finely as the file counts.
        #expect(abs(cut - 2.2345) <= 1.0 / 600)
        #expect(abs(shorter.duration - (whole.duration - cut)) < 0.001)

        let footage = try await FootageReader(url: url)

        // At the start, the screen as it had been since 0.7. Then just before and just after each change.
        for (original, gray) in [(cut, 80), (3.49, 80), (3.51, 110), (3.56, 140), (4.89, 140), (4.91, 170), (5.85, 170)] {
            let time = original - cut
            let frame = try #require(footage.frame(at: time))
            let still = try #require(try await VideoStills.make(video: url, times: [time]).first)
            #expect(abs(Pixels.read(buffer: frame, x: 32, y: 32).y - gray) <= 6, "The export at \(original)")
            #expect(abs(try self.gray(jpeg: still.jpeg) - gray) <= 6, "A still at \(original)")
        }
    }

    private func writeVideo(to url: URL, frames: [(time: Double, gray: UInt8)]) async throws {
        let writer = try FrameWriter(url: url, fileType: .mov, settings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64
        ], info: VideoInfo(width: 64, height: 64, duration: 0))
        try writer.start()

        for frame in frames {
            try await writer.append(buffer: try Pixels.makeBuffer(width: 64, height: 64, gray: frame.gray),
                                    at: CMTime(seconds: frame.time, preferredTimescale: 600))
        }

        try await writer.finish()
    }

    /// The gray in the middle of a picture.
    private func gray(jpeg: Data) throws -> Int {
        let source = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Int(pixel[1])
    }
}
