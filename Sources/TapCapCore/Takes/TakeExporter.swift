//
//  TakeExporter.swift
//  TapCap
//
//  Created on 12/15/26.
//

import CoreGraphics
import Foundation

/// Writes a take's touch overlay and combined video.
public enum TakeExporter {

    /// The touches to draw for a take: read again from Maestro's driver log while it still
    /// exists (so parser fixes apply), otherwise the ones saved with the take.
    @concurrent
    public static func touches(of take: Take) async throws -> [Touch] {
        guard let path = take.record.driverLog, FileManager.default.fileExists(atPath: path) else {
            return take.record.touches
        }

        let info = try await VideoInfo.load(url: take.recordingURL)
        return try MaestroLogSource.touches(log: URL(fileURLWithPath: path), recordingStart: take.record.recordingStart,
                                            duration: info.duration, scale: take.record.scale,
                                            screen: CGSize(width: info.width, height: info.height))
    }

    /// The settings to export with: the take's TapCap file as it is now, or the settings saved
    /// with the take if the file is gone. The second value is a warning, if there is one.
    ///
    /// - Parameter tapCapFile: where the TapCap file is now, if it may have moved since the take.
    public static func settings(of take: Take, tapCapFile: URL? = nil) -> (TapCapSettings, String?) {
        let url = tapCapFile ?? URL(fileURLWithPath: take.record.tapCapFile)

        do {
            return (try TapCapFile.load(url: url).settings, nil)
        } catch {
            guard let saved = take.record.settings else {
                return (TapCapSettings(), "Using TapCap's default style: the take's TapCap file can't be read (\(error)), and neither can the settings saved with the take.")
            }

            return (saved, "Using the settings saved with the take, because \(error)")
        }
    }

    /// What an export made.
    public struct Exported: Sendable {

        /// The outputs made besides the original, in order. One asked for can be missing: the App Store's, for
        /// an Android take.
        public var outputs: [VideoOutput]

        /// About the outputs: an App Store preview that App Store Connect will refuse for its length.
        public var warnings: [String]

        /// The take's folders that were written, the original's first.
        public var folderNames: [String] {
            return [Take.originalFolderName] + self.outputs.map(\.folderName)
        }
    }

    /// Renders the touch overlay and combined video at the size the take was recorded, then all three videos at
    /// each output's size the settings ask for.
    ///
    /// They're made in a temporary folder and moved into the take once all of them are done. So a render that's stopped
    /// (by cancelling the task) or fails leaves the take as it was, with the videos it already had.
    ///
    /// - Parameters:
    ///   - frameRate: for every video but an App Store preview, which is never over 30.
    ///   - progress: the fraction done, 0 to 1.
    @discardableResult
    @concurrent
    public static func export(take: Take, settings: TapCapSettings, frameRate: Int, renderer: TouchRenderer,
                              progress: @escaping @Sendable (Double) -> Void) async throws -> Exported {
        // On the take's own disk, so moving the videos is instant.
        let temporary = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: take.folder, create: true)

        defer {
            try? FileManager.default.removeItem(at: temporary)
        }

        let rendered = Take(folder: temporary, record: take.record)

        let exported = try await self.waitUnlessCancelled {
            return try await self.write(take: take, to: rendered, settings: settings, frameRate: frameRate, renderer: renderer, progress: progress)
        }

        try self.move(videosOf: rendered, to: take, outputs: exported.outputs)

        // Noted with the take, so a later style change shows the export is out of date.
        var finished = take
        finished.record.exportedSettings = settings
        try finished.save()
        return exported
    }

    /// Waits for some work, or throws as soon as this task is cancelled. Reading a video's frames waits for macOS, and
    /// once, macOS never answered. Work stuck like that can't notice it's been cancelled, so it's left behind. It only
    /// writes to a temporary folder.
    static func waitUnlessCancelled<Value: Sendable>(work: @escaping @Sendable () async throws -> Value) async throws -> Value {
        let (results, sending) = AsyncStream<Result<Value, any Error>>.makeStream()
        let worker = Task(executorPreference: RenderExecutor()) {
            return try await work()
        }

        Task {
            sending.yield(await worker.result)
        }

        // Ends without a result if this task is cancelled.
        for await result in results {
            return try result.get()
        }

        worker.cancel()
        throw CancellationError()
    }

    /// Replaces a take's videos with the ones just rendered.
    private static func move(videosOf rendered: Take, to take: Take, outputs: [VideoOutput]) throws {
        var videos: [(TakeVideo, VideoOutput?)] = [(.touchOverlay, nil), (.combined, nil)]

        for output in outputs {
            try FileManager.default.createDirectory(at: Take.videoFolder(take: take.folder, output: output), withIntermediateDirectories: true)

            for video in TakeVideo.allCases {
                videos.append((video, output))
            }
        }

        for (video, output) in videos {
            let from = rendered.url(of: video, output: output)
            let to = take.url(of: video, output: output)

            if take.has(video: video, output: output) {
                _ = try FileManager.default.replaceItemAt(to, withItemAt: from, options: .usingNewMetadataOnly)
            } else {
                try FileManager.default.moveItem(at: from, to: to)
            }
        }
    }

    /// Renders a take's videos into the folders of `rendered`, a take in a temporary folder.
    @concurrent
    private static func write(take: Take, to rendered: Take, settings: TapCapSettings, frameRate: Int, renderer: TouchRenderer,
                              progress: @escaping @Sendable (Double) -> Void) async throws -> Exported {
        let touches = try await self.touches(of: take)
        let info = try await VideoInfo.load(url: take.recordingURL)
        let overlay = TouchOverlay(touches: touches, style: settings.style)
        let (outputs, warnings) = self.outputs(of: take, settings: settings, info: info)

        // Each output's three videos take about as long as the original two together.
        let steps = 2.0 + 2.0 * Double(outputs.count)
        let report = { (step: Double, fraction: Double) in
            progress((step + fraction) / steps)
        }

        try FileManager.default.createDirectory(at: Take.videoFolder(take: rendered.folder, output: nil), withIntermediateDirectories: true)

        try await OverlayWriter.write(overlay: overlay, size: info, fps: frameRate, to: rendered.touchOverlayURL, recording: take.recordingURL,
                                      renderer: renderer) { done, total in
            report(0, Double(done) / Double(max(total, 1)))
        }

        try await CombinedVideoWriter.write(overlay: overlay, over: take.recordingURL, fps: frameRate, to: rendered.combinedURL, renderer: renderer,
                                            clicks: self.clicks(of: take, settings: settings, touches: touches)) { done, total in
            report(1, done / max(total, 0.001))
        }

        let background = RGBColor(hex: settings.letterboxColor) ?? RGBColor(red: 0, green: 0, blue: 0)

        for (index, output) in outputs.enumerated() {
            try FileManager.default.createDirectory(at: Take.videoFolder(take: rendered.folder, output: output.output), withIntermediateDirectories: true)
            let videos: [(TakeVideo, OutputWriter.Format)] = [(.recording, .h264), (.touchOverlay, .proRes4444), (.combined, .h264)]

            for (part, (video, format)) in videos.enumerated() {
                // The recording is the take's own; the other two have just been rendered.
                let source = video == .recording ? take.recordingURL : rendered.url(of: video)

                try await OutputWriter.write(from: source, to: rendered.url(of: video, output: output.output), output: output.output,
                                             size: output.size, fps: output.output.frameRate(rendering: frameRate), format: format, background: background) { fraction in
                    report(2 + 2 * Double(index), (Double(part) + fraction) / Double(videos.count) * 2)
                }
            }
        }

        return Exported(outputs: outputs.map(\.output), warnings: warnings)
    }

    /// The take's click track, if it's asked for and the take's flow had a beat. Only the combined video at the size it was
    /// recorded gets it: the outputs are for showing people, so they stay silent.
    private static func clicks(of take: Take, settings: TapCapSettings, touches: [Touch]) -> ClickTrack? {
        guard settings.clickTrack, let beat = take.record.beat, let first = beat.first(touches: touches) else {
            return nil
        }

        return ClickTrack(firstBeat: first, interval: beat.interval)
    }

    /// The outputs the settings ask for that there are for this take, each with its size, and warnings about them.
    private static func outputs(of take: Take, settings: TapCapSettings, info: VideoInfo) -> ([(output: VideoOutput, size: CGSize)], [String]) {
        let platform = take.record.device.platform ?? .iOS

        // The size as the take is shown: a landscape take's frames are stored portrait and marked turned.
        let shown = CGRect(x: 0, y: 0, width: info.width, height: info.height).applying(info.transform).size
        var outputs: [(output: VideoOutput, size: CGSize)] = []
        var warnings: [String] = []

        for output in settings.outputs {

            // An App Store preview of an Android take is skipped without a warning: the app says so where outputs
            // are chosen, and a project recorded on both platforms would warn on every Android take.
            guard let size = output.size(screen: shown, platform: platform) else {
                continue
            }

            outputs.append((output, size))

            if let warning = output.lengthWarning(duration: info.duration) {
                warnings.append(warning)
            }
        }

        return (outputs, warnings)
    }
}
