//
//  RecordingStart.swift
//  TapCap
//
//  Created on 12/23/26.
//

import AVFoundation

/// Cuts the start off a recording, without encoding it again: its frames stay exactly as they were recorded.
enum RecordingStart {

    /// A QuickTime movie counts time in 600ths of a second. A cut between two of them would move every frame a
    /// little, and the touches wouldn't.
    private static let timescale: CMTimeScale = 600

    /// Cuts the start off, replacing the file, and returns exactly how many seconds went. If it fails, the
    /// recording is left as it was.
    @concurrent
    static func cut(seconds: Double, from url: URL) async throws -> Double {
        let asset = AVURLAsset(url: url)
        let start = CMTime(seconds: seconds, preferredTimescale: Self.timescale)

        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            throw VideoError.readFailed(url, nil)
        }

        let shorter = url.deletingLastPathComponent().appendingPathComponent("\(UUID().uuidString).mov")

        defer {
            try? FileManager.default.removeItem(at: shorter)
        }

        export.timeRange = CMTimeRange(start: start, end: try await asset.load(.duration))
        try await export.export(to: shorter, as: .mov)
        _ = try FileManager.default.replaceItemAt(url, withItemAt: shorter)
        return start.seconds
    }
}
