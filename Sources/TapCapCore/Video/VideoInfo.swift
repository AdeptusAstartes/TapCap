//
//  VideoInfo.swift
//  TapCap
//
//  Created on 12/17/26.
//

import AVFoundation

/// Size and length of a video.
public struct VideoInfo: Equatable, Sendable {
    public var width: Int
    public var height: Int
    public var duration: Double

    /// The recording's color tags (primaries, transfer function, matrix), as AVFoundation's color
    /// properties, or nil if it has none. TapCap's videos are tagged the same, so they match it:
    /// the simulator records in Display P3, and untagged video is read as standard HD color.
    public var colorProperties: [String: String]?

    /// How players turn the stored frames to show them. The simulator stores a landscape take's frames
    /// portrait and marks them turned (fixed when recording starts), and touches are in the stored
    /// frames' pixels, so TapCap draws into portrait frames and marks its videos turned the same way.
    public var transform: CGAffineTransform

    public init(width: Int, height: Int, duration: Double, colorProperties: [String: String]? = nil,
                transform: CGAffineTransform = .identity) {
        self.width = width
        self.height = height
        self.duration = duration
        self.colorProperties = colorProperties
        self.transform = transform
    }

    public static func load(url: URL) async throws -> VideoInfo {
        let asset = AVURLAsset(url: url)

        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw VideoError.noVideoTrack(url)
        }

        let size = try await track.load(.naturalSize)
        let duration = try await asset.load(.duration)
        let formats = try await track.load(.formatDescriptions)
        let transform = try await track.load(.preferredTransform)
        return VideoInfo(width: Int(size.width), height: Int(size.height), duration: duration.seconds,
                         colorProperties: formats.first.flatMap { format in
                             return Self.colorProperties(of: format)
                         },
                         transform: transform)
    }

    /// A video track's color tags as AVFoundation color properties, if it has all three.
    static func colorProperties(of format: CMFormatDescription) -> [String: String]? {
        let extensions = CMFormatDescriptionGetExtensions(format) as? [String: Any] ?? [:]

        guard let primaries = extensions[kCVImageBufferColorPrimariesKey as String] as? String,
              let transfer = extensions[kCVImageBufferTransferFunctionKey as String] as? String,
              let matrix = extensions[kCVImageBufferYCbCrMatrixKey as String] as? String else {
            return nil
        }

        return [
            AVVideoColorPrimariesKey: primaries,
            AVVideoTransferFunctionKey: transfer,
            AVVideoYCbCrMatrixKey: matrix
        ]
    }

    /// Writer settings with the recording's color tags added, if it has them.
    func tagged(settings: [String: Any]) -> [String: Any] {
        var settings = settings

        if let colorProperties = self.colorProperties {
            settings[AVVideoColorPropertiesKey] = colorProperties
        }

        return settings
    }
}
