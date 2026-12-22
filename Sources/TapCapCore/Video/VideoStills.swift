//
//  VideoStills.swift
//  TapCap
//
//  Created on 12/22/26.
//

import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Pictures of a video at given moments, small enough to send to an agent so it can see what a take shows.
public enum VideoStills {

    /// The longest side, in pixels: enough to read a phone's screen.
    static let longestSide = 1000.0

    public struct Still: Sendable {
        public var time: Double
        public var jpeg: Data
    }

    /// - Parameter times: in seconds. Any past either end give the first or last frame.
    @concurrent
    public static func make(video: URL, times: [Double]) async throws -> [Still] {
        let info = try await VideoInfo.load(url: video)
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: video))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: Self.longestSide, height: Self.longestSide)

        // The exact frame, or a touch that's only there for a moment is missed.
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let last = max(info.duration - 0.05, 0)
        var stills: [Still] = []

        for time in times {
            let time = min(max(time, 0), last)
            let image = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
            stills.append(Still(time: time, jpeg: try Self.jpeg(image: image, video: video)))
        }

        return stills
    }

    private static func jpeg(image: CGImage, video: URL) throws -> Data {
        let data = NSMutableData()

        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSURLErrorKey: video])
        }

        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary)

        guard CGImageDestinationFinalize(destination) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSURLErrorKey: video])
        }

        return data as Data
    }
}
