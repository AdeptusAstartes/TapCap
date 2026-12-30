//
//  TakeRenderTests.swift
//  TapCap
//
//  Created on 12/26/26.
//

import AVFoundation
import Foundation
import Testing
@testable import TapCapCore

/// Stopping a render always works, even when it's stuck, and never costs anyone a video.
struct TakeRenderTests {

    // MARK: - Stopping
    @Test func aNewTakeStoppedWhileRenderingKeepsItsRecording() async throws {
        let take = try await self.makeTake()
        let recording = try Data(contentsOf: take.recordingURL)

        #expect(try await self.render(take: take, stopAt: 0.3) == nil)
        #expect(!take.isExported)
        #expect(try Data(contentsOf: take.recordingURL) == recording)
        #expect(try Take.load(folder: take.folder).record == take.record)
        #expect(try self.files(of: take) == [".take.json", "Original/recording.mov"])
    }

    /// Stopped at any point, even with some of the new videos finished, all the old ones are still there.
    @Test(arguments: [0.1, 0.4, 0.8])
    func aTakeStoppedWhileRenderingAgainKeepsItsVideos(stop: Double) async throws {
        let take = try await self.makeTake()
        try #require(try await self.render(take: take) != nil)
        let files = try self.files(of: take)
        let before = try self.contents(of: take)

        #expect(try await self.render(take: take, stopAt: stop) == nil)
        #expect(try self.files(of: take) == files)
        #expect(try self.contents(of: take) == before)
    }

    @Test func renderingAgainReplacesTheVideos() async throws {
        let take = try await self.makeTake()
        try #require(try await self.render(take: take) != nil)
        let files = try self.files(of: take)
        let before = try Data(contentsOf: take.combinedURL)

        var settings = Self.settings
        settings.style.color = "#00FF00"
        let exported = try await TakeRender().run(take: take, settings: settings, frameRate: 30, renderer: try TouchRenderer()) { fraction in
        }

        #expect(exported?.outputs == [.square])
        #expect(try self.files(of: take) == files)
        #expect(try Data(contentsOf: take.combinedURL) != before)
        #expect(try Take.load(folder: take.folder).record.exportedSettings == settings)
    }

    /// Only the combined video gets clicks, only if they're asked for, and only if the take's flow had a beat.
    @Test func aClickTrackNeedsABeat() async throws {
        var take = try await self.makeTake()
        var settings = Self.settings

        // Without clicks, there's still a silent track.
        #expect(try await self.hasClicks(take: take, settings: settings) == false)
        settings.clickTrack = true
        #expect(try await self.hasClicks(take: take, settings: settings) == false)

        take.record.beat = Beat(tempo: 120)
        #expect(try await self.hasClicks(take: take, settings: settings))
        #expect(try await self.loudest(video: take.url(of: .combined, output: .square)) == 0)
    }

    @Test func aRenderStoppedBeforeItBeginsNeverRuns() async throws {
        let take = try await self.makeTake()
        let render = TakeRender()
        render.stop()
        let exported = try await render.run(take: take, settings: Self.settings, frameRate: 30, renderer: try TouchRenderer()) { fraction in
        }

        #expect(exported == nil)
        #expect(!take.isExported)
    }

    /// A bug we had: macOS never handed over a video's next frame, and the render waited for it forever.
    @Test(.timeLimit(.minutes(1)))
    func aStuckRenderCanBeStopped() async throws {
        // Waits as reading a frame does then, without noticing it's been cancelled, but holds no thread: on a Mac with few
        // cores, that would stop every other test, too.
        let (stuck, free) = AsyncStream<Void>.makeStream()
        let render = Task {
            try await TakeExporter.waitUnlessCancelled {
                await Task.detached {
                    for await _ in stuck {
                    }
                }.value
            }
        }

        try await Task.sleep(for: .milliseconds(200))
        render.cancel()

        await #expect(throws: CancellationError.self) {
            try await render.value
        }

        free.finish()
    }

    // MARK: - Several at once
    /// A bug we had: with as many renders as Swift has threads for async code, macOS had none left to read the videos on.
    @Test(.timeLimit(.minutes(2)))
    func moreRendersThanThreadsFinish() async throws {
        try await withThrowingTaskGroup(of: Bool.self) { group in
            for _ in 0...ProcessInfo.processInfo.activeProcessorCount {
                group.addTask {
                    return try await self.render(take: try await self.makeTake()) != nil
                }
            }

            for try await isRendered in group {
                #expect(isRendered)
            }
        }
    }

    // MARK: - Helpers
    private static var settings: TapCapSettings {
        var settings = TapCapSettings()
        settings.outputs = [.square]
        return settings
    }

    /// A take with two seconds of a gray screen and one tap, not rendered.
    private func makeTake() async throws -> Take {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: Take.videoFolder(take: folder, output: nil), withIntermediateDirectories: true)
        let touch = Touch(kind: .tap, start: 0.5, from: VideoPoint(x: 128, y: 128), to: VideoPoint(x: 128, y: 128), move: 0)
        let record = TakeRecord(tapCapFile: "/a.tapcap", flow: "/a.yaml",
                                device: TakeDevice(device: SimulatorDevice(udid: "UDID", name: "iPhone", deviceType: "type")), scale: 1,
                                recordingStart: Date(timeIntervalSince1970: 1_000_000), driverLog: nil, touches: [touch], passed: true,
                                runnerVersion: "2.14.0", deviceToolVersion: "27.2", tapCapVersion: "1.0.0", settings: Self.settings)
        let take = Take(folder: folder, record: record)
        try take.save()

        let footage = try FrameWriter(url: take.recordingURL, fileType: .mov, settings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 256, AVVideoHeightKey: 256
        ], info: VideoInfo(width: 256, height: 256, duration: 2))
        try footage.start()
        let gray = try Pixels.makeBuffer(width: 256, height: 256, gray: 128)

        for frame in 0..<60 {
            try await footage.append(buffer: gray, at: CMTime(value: CMTimeValue(frame), timescale: 30))
        }

        try await footage.finish()
        return take
    }

    /// Renders a take, and stops once it's this far along.
    private func render(take: Take, stopAt stop: Double? = nil) async throws -> TakeExporter.Exported? {
        let render = TakeRender()

        return try await render.run(take: take, settings: Self.settings, frameRate: 30, renderer: try TouchRenderer()) { fraction in
            if let stop, fraction >= stop {
                render.stop()
            }
        }
    }

    /// Renders a take, and says whether its combined video has clicks.
    private func hasClicks(take: Take, settings: TapCapSettings) async throws -> Bool {
        let exported = try await TakeRender().run(take: take, settings: settings, frameRate: 30, renderer: try TouchRenderer()) { fraction in
        }

        #expect(exported != nil)
        return try await self.loudest(video: take.combinedURL) > 10_000
    }

    /// The loudest sample in a video's sound, of 32,767.
    private func loudest(video: URL) async throws -> Int {
        let asset = AVURLAsset(url: video)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false
        ])
        reader.add(output)
        reader.startReading()
        var loudest = 0

        while let piece = output.copyNextSampleBuffer() {
            let data = try #require(piece.dataBuffer).dataBytes()
            let samples = data.withUnsafeBytes { bytes in
                return Array(bytes.bindMemory(to: Int16.self))
            }

            loudest = max(loudest, samples.map { sample in
                return abs(Int(sample))
            }.max() ?? 0)
        }

        return loudest
    }

    /// Everything in a take's folder, by its path there.
    private func files(of take: Take) throws -> [String] {
        return try FileManager.default.subpathsOfDirectory(atPath: take.folder.path).filter { path in
            var isFolder: ObjCBool = false
            FileManager.default.fileExists(atPath: take.folder.appendingPathComponent(path).path, isDirectory: &isFolder)
            return !isFolder.boolValue
        }.sorted()
    }

    private func contents(of take: Take) throws -> [Data] {
        return try self.files(of: take).map { path in
            return try Data(contentsOf: take.folder.appendingPathComponent(path))
        }
    }
}
