//
//  TakeExporter.swift
//  Adept
//
//  Created on 12/15/26.
//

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

    /// The settings to export with: the take's Adept file as it is now, or the settings saved
    /// with the take if the file is gone. The second value is a warning, if there is one.
    ///
    /// - Parameter adeptFile: where the Adept file is now, if it may have moved since the take.
    public static func settings(of take: Take, adeptFile: URL? = nil) -> (AdeptSettings, String?) {
        let url = adeptFile ?? URL(fileURLWithPath: take.record.adeptFile)

        do {
            return (try AdeptFile.load(url: url).settings, nil)
        } catch {
            guard let saved = take.record.settings else {
                return (AdeptSettings(), "Using Adept's default style: the take's Adept file can't be read (\(error)), and neither can the settings saved with the take.")
            }

            return (saved, "Using the settings saved with the take, because \(error)")
        }
    }

    /// Renders both files.
    ///
    /// - Parameter progress: the fraction done, 0 to 1.
    @concurrent
    public static func export(take: Take, settings: AdeptSettings, renderer: TouchRenderer, progress: @escaping (Double) -> Void) async throws {
        let touches = try await self.touches(of: take)
        let info = try await VideoInfo.load(url: take.recordingURL)
        let overlay = TouchOverlay(touches: touches, style: settings.style)

        try await OverlayWriter.write(overlay: overlay, size: info, to: take.touchOverlayURL, recording: take.recordingURL, renderer: renderer) { done, total in
            progress(0.5 * Double(done) / Double(max(total, 1)))
        }

        try await CombinedVideoWriter.write(overlay: overlay, over: take.recordingURL, to: take.combinedURL, renderer: renderer) { done, total in
            progress(0.5 + 0.5 * done / max(total, 0.001))
        }

        // Noted with the take, so a later style change shows the export is out of date.
        var exported = take
        exported.record.exportedSettings = settings
        try exported.save()
    }
}
