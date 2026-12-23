//
//  TakePreviewTests.swift
//  TapCap
//
//  Created on 12/23/26.
//

import TapCapCore
import AVFoundation
import Testing
@testable import TapCap

/// The center's Preview of a take, asked for its frames and touches as the display asks, with no window.
///
/// A bug we had: the touches moved only when the recording had a new frame. The simulator records one only when its
/// screen changes, so over a still screen no touches were drawn. The recording here is that: a single frame.
@MainActor
@Suite(.serialized)
final class TakePreviewTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "TakePreviewTests-\(UUID().uuidString)")

    /// Far enough apart that only one is on screen at a time.
    private let touches = [
        Touch(kind: .tap, start: 0.5, from: VideoPoint(x: 100, y: 100), to: VideoPoint(x: 100, y: 100), move: 0),
        Touch(kind: .swipe, start: 2, from: VideoPoint(x: 60, y: 400), to: VideoPoint(x: 260, y: 400), move: 0.5),
        Touch(kind: .tap, start: 4, from: VideoPoint(x: 200, y: 200), to: VideoPoint(x: 200, y: 200), move: 0)
    ]

    deinit {
        try? FileManager.default.removeItem(at: self.folder)
    }

    @Test func touchesMoveOverAStillScreenWhilePlaying() async throws {
        let editor = StyleEditorViewModel()
        let preview = try await self.openPreview(editor: editor)
        let composer = TouchComposer(style: editor.style)

        #expect(!preview.isPlaying, "It plays only when asked to")

        // The moments each touch was drawn at. At the end it's played again, so a slow Mac gets more than one try.
        var moments = self.touches.map { touch in
            return Set<Float>()
        }

        try await self.wait {
            if !preview.isPlaying {
                preview.playOrPause()
            }

            _ = preview.currentFrame()

            if let time = preview.currentTouches().shapes.first?.time {
                for (index, touch) in self.touches.enumerated() where (touch.start...composer.endTime(of: touch)).contains(Double(time)) {
                    moments[index].insert(time)
                }
            }

            return moments.allSatisfy { times in
                return times.count >= 3
            }
        }

        #expect(preview.currentFrame() != nil)
    }

    @Test func itStopsAtTheEndAndThenPlaysFromTheStart() async throws {
        let preview = try await self.openPreview(editor: StyleEditorViewModel())
        preview.seek(to: 5.5)
        preview.playOrPause()
        #expect(preview.isPlaying)

        try await self.wait {
            return !preview.isPlaying
        }

        #expect(preview.currentTime >= 5.5)

        preview.playOrPause()
        #expect(preview.isPlaying)

        try await self.wait {
            return preview.currentTime > 0 && preview.currentTime < 3
        }

        #expect(preview.isPlaying)
    }

    @Test func pausedTouchesAreTheOnesAtThatMoment() async throws {
        let editor = StyleEditorViewModel()
        let preview = try await self.openPreview(editor: editor)
        let overlay = TouchOverlay(touches: self.touches, style: editor.style)

        // During the swipe, then back to the first tap. Both are whole 600ths of a second, which seeks round to.
        for moment in [2.25, 0.55] {
            let expected = overlay.frame(at: moment)
            try #require(!expected.isEmpty)
            preview.seek(to: moment)

            try await self.wait {
                _ = preview.currentFrame()
                return preview.currentTouches() == expected
            }

            // They stay there.
            for _ in 0..<10 {
                try await Task.sleep(for: .milliseconds(30))
                _ = preview.currentFrame()
                #expect(preview.currentTouches() == expected)
            }
        }
    }

    // MARK: - Helpers
    /// The preview with a take made for the test, not playing yet.
    private func openPreview(editor: StyleEditorViewModel) async throws -> TakePreviewViewModel {
        try await self.makeTake()
        let preview = TakePreviewViewModel(editor: editor)
        preview.load(folder: self.folder)

        try await self.wait {
            return preview.viewState != .loading
        }

        try #require(preview.viewState == .ready)
        return preview
    }

    private func wait(until condition: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(30)
        var isMet = condition()

        while !isMet && clock.now < deadline {
            try await Task.sleep(for: .milliseconds(15))
            isMet = condition()
        }

        try #require(isMet, "It didn't happen in 30 seconds")
    }

    /// Makes a take as `tapcap take` leaves it, with only its recording.
    private func makeTake() async throws {
        let recording = Take.videoFolder(take: self.folder, output: nil).appendingPathComponent(TakeVideo.recording.fileName)
        try FileManager.default.createDirectory(at: recording.deletingLastPathComponent(), withIntermediateDirectories: true)
        try await self.makeStillRecording(url: recording)
        let touches = String(decoding: try JSONEncoder().encode(self.touches), as: UTF8.self)
        let record = """
            {
              "tapCapFile": "/tmp/Example.tapcap",
              "tapCapVersion": "development build",
              "device": { "deviceType": "iPhone", "name": "iPhone", "platform": "iOS", "udid": "test" },
              "deviceToolVersion": "27.2",
              "flow": "/tmp/journey.yaml",
              "format": 4,
              "passed": true,
              "recordingStart": "2026-12-17T15:00:00.000Z",
              "runner": "maestro",
              "runnerVersion": "2.14.0",
              "scale": 3,
              "touches": \(touches)
            }
            """
        try record.write(to: self.folder.appendingPathComponent(Take.recordFileName), atomically: true, encoding: .utf8)
    }

    /// Six seconds of a gray screen, in one frame.
    private func makeStillRecording(url: URL) async throws {
        let width = 320
        let height = 640
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        try #require(writer.startWriting())
        writer.startSession(atSourceTime: .zero)

        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
        let pixels = try #require(buffer)
        CVPixelBufferLockBaseAddress(pixels, [])
        memset(CVPixelBufferGetBaseAddress(pixels), 0x80, CVPixelBufferGetDataSize(pixels))
        CVPixelBufferUnlockBaseAddress(pixels, [])
        try #require(adaptor.append(pixels, withPresentationTime: .zero))

        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: 6, timescale: 1))
        await writer.finishWriting()
        try #require(writer.status == .completed, "\(String(describing: writer.error))")
    }
}
