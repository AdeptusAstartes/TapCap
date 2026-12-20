//
//  FootageReader.swift
//  TapCap
//
//  Created on 12/17/26.
//

import AVFoundation
import CoreVideo

/// Reads a recording frame by frame, for drawing over (the combined video) or distorting (distortion
/// effects, in the overlay). The simulator records only when the screen changes, so
/// its frames can be seconds apart: `frame(at:)` gives the latest frame at a moment, and the first
/// frame before that frame's timestamp. Times must only move forward.
final class FootageReader {
    let url: URL
    private let reader: AVAssetReader
    private let output: AVAssetReaderTrackOutput
    private var upcoming: CMSampleBuffer?
    private var current: CVPixelBuffer?

    init(url: URL) async throws {
        let asset = AVURLAsset(url: url)

        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw VideoError.noVideoTrack(url)
        }

        self.url = url
        self.reader = try AVAssetReader(asset: asset)
        self.output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ])
        self.reader.add(self.output)

        guard self.reader.startReading() else {
            throw VideoError.readFailed(url, self.reader.error)
        }

        self.upcoming = self.output.copyNextSampleBuffer()
        self.current = self.upcoming.flatMap { sample in
            return CMSampleBufferGetImageBuffer(sample)
        }
    }

    /// The screen as it was at a moment, in seconds from the start.
    func frame(at time: Double) -> CVPixelBuffer? {
        while let sample = self.upcoming, CMSampleBufferGetPresentationTimeStamp(sample).seconds <= time {
            if let image = CMSampleBufferGetImageBuffer(sample) {
                self.current = image
            }

            self.upcoming = self.output.copyNextSampleBuffer()
        }

        return self.current
    }

    /// Throws if reading failed along the way.
    func checkForFailure() throws {
        if self.reader.status == .failed {
            throw VideoError.readFailed(self.url, self.reader.error)
        }
    }
}
