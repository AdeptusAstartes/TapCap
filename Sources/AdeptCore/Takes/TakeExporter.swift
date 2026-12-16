//
//  TakeExporter.swift
//  Adept
//
//  Created on 12/15/26.
//

import AVFoundation
import CoreVideo
import Foundation

/// Writes a take's `touches.mov` and `preview.mp4`.
public enum TakeExporter {

    /// The touches to draw for a take: read again from Maestro's driver log while it still
    /// exists (so parser fixes apply), otherwise the ones saved with the take.
    @concurrent
    public static func touches(of take: Take) async throws -> [Touch] {
        guard let path = take.record.driverLog, FileManager.default.fileExists(atPath: path) else {
            return take.record.touches
        }

        let info = try await VideoInfo.load(url: take.recordingURL)
        let events = try DriverLog.events(at: URL(fileURLWithPath: path))
        return Touch.touches(from: events, recordingStart: take.record.recordingStart, duration: info.duration, scale: take.record.scale)
    }

    /// The settings to export with: the take's Adept file as it is now, or the settings saved
    /// with the take if the file is gone. The second value is a warning, if there is one.
    public static func settings(of take: Take) -> (AdeptSettings, String?) {
        let url = URL(fileURLWithPath: take.record.adeptFile)

        do {
            return (try AdeptFile.load(url: url).settings, nil)
        } catch {
            return (take.record.settings, "Using the settings saved with the take, because \(error)")
        }
    }

    /// Renders both files.
    ///
    /// - Parameter progress: the fraction done, 0 to 1.
    @concurrent
    public static func export(take: Take, settings: AdeptSettings, renderer: TouchRenderer, progress: @escaping (Double) -> Void) async throws {
        let touches = try await self.touches(of: take)
        let info = try await VideoInfo.load(url: take.recordingURL)
        var colors: [RGBColor?] = []

        if settings.sampleColor.enabled {
            colors = try await self.sampleColors(touches: touches, recording: take.recordingURL, settings: settings.sampleColor)
        }

        let overlay = TouchOverlay(touches: touches, style: settings.style, colors: colors)

        try await OverlayWriter.write(overlay: overlay, size: info, to: take.overlayURL, renderer: renderer) { done, total in
            progress(0.5 * Double(done) / Double(max(total, 1)))
        }

        try await PreviewWriter.write(overlay: overlay, over: take.recordingURL, to: take.previewURL, renderer: renderer) { done, total in
            progress(0.5 + 0.5 * done / max(total, 0.001))
        }

        // Noted with the take, so a later style change shows the export is out of date.
        var exported = take
        exported.record.exportedSettings = settings
        try exported.save()
    }

    /// For each touch, the color under it in the frame just before it lands (nil where the
    /// footage has no real color there).
    @concurrent
    public static func sampleColors(touches: [Touch], recording: URL, settings: ColorSampling) async throws -> [RGBColor?] {
        var colors = [RGBColor?](repeating: nil, count: touches.count)

        let order = touches.indices.sorted { first, second in
            return touches[first].start < touches[second].start
        }

        let asset = AVURLAsset(url: recording)

        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw VideoError.noVideoTrack(recording)
        }

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        reader.add(output)

        guard reader.startReading() else {
            throw VideoError.readFailed(recording, reader.error)
        }

        var next = 0
        var previous: CVPixelBuffer?

        while next < order.count, let sample = output.copyNextSampleBuffer() {
            guard let frame = CMSampleBufferGetImageBuffer(sample) else {
                continue
            }

            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds

            // Every touch that lands at or before this frame samples the frame before it.
            while next < order.count && touches[order[next]].start <= time {
                let index = order[next]
                colors[index] = ColorSampler.color(in: previous ?? frame, at: touches[index].from, settings: settings)
                next += 1
            }

            previous = frame
        }

        reader.cancelReading()
        return colors
    }
}
