//
//  VideoWriting.swift
//  Adept
//
//  Created on 12/15/26.
//

import AVFoundation
import CoreVideo
import VideoToolbox

public enum VideoError: Error, CustomStringConvertible {
    case noVideoTrack(URL)
    case cantAddInput(URL)
    case noPixelBuffer
    case writeFailed(URL, Error?)
    case readFailed(URL, Error?)

    public var description: String {
        switch self {
        case .noVideoTrack(let url):
            return "\(url.path) has no video track."

        case .cantAddInput(let url):
            return "Couldn't set up writing \(url.path)."

        case .noPixelBuffer:
            return "Couldn't get a frame buffer to draw into."

        case .writeFailed(let url, let error):
            return "Writing \(url.path) failed: \(error?.localizedDescription ?? "unknown error")."

        case .readFailed(let url, let error):
            return "Reading \(url.path) failed: \(error?.localizedDescription ?? "unknown error")."
        }
    }
}

/// Size and length of a video.
public struct VideoInfo: Equatable, Sendable {
    public var width: Int
    public var height: Int
    public var duration: Double

    /// The recording's color tags (primaries, transfer function, matrix), as AVFoundation's color
    /// properties, or nil if it has none. Adept's videos are tagged the same, so they match it:
    /// the simulator records in Display P3, and untagged video is read as standard HD color.
    public var colorProperties: [String: String]?

    /// How players turn the stored frames to show them. The simulator stores a landscape take's frames
    /// portrait and marks them turned (fixed when recording starts), and touches are in the stored
    /// frames' pixels, so Adept draws into portrait frames and marks its videos turned the same way.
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

/// What both writers share: one video input fed from a pool of Metal-compatible BGRA buffers, tagged
/// with the recording's colors and turned like it.
struct FrameWriter {
    let url: URL
    let writer: AVAssetWriter
    let input: AVAssetWriterInput
    let adaptor: AVAssetWriterInputPixelBufferAdaptor

    init(url: URL, fileType: AVFileType, settings: [String: Any], info: VideoInfo) throws {
        try? FileManager.default.removeItem(at: url)

        self.url = url
        writer = try AVAssetWriter(outputURL: url, fileType: fileType)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: info.tagged(settings: settings))
        input.expectsMediaDataInRealTime = false
        input.transform = info.transform
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: info.width,
            kCVPixelBufferHeightKey as String: info.height,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ])

        guard writer.canAdd(input) else {
            throw VideoError.cantAddInput(url)
        }

        writer.add(input)
    }

    func start() throws {
        guard writer.startWriting() else {
            throw VideoError.writeFailed(url, writer.error)
        }

        writer.startSession(atSourceTime: .zero)
    }

    func makeBuffer() throws -> CVPixelBuffer {
        guard let pool = adaptor.pixelBufferPool else {
            throw VideoError.noPixelBuffer
        }

        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)

        guard let buffer else {
            throw VideoError.noPixelBuffer
        }

        return buffer
    }

    func append(buffer: CVPixelBuffer, at time: CMTime) async throws {
        while !input.isReadyForMoreMediaData {
            try await Task.sleep(for: .milliseconds(2))
        }

        guard adaptor.append(buffer, withPresentationTime: time) else {
            throw VideoError.writeFailed(url, writer.error)
        }
    }

    func finish() async throws {
        input.markAsFinished()
        await writer.finishWriting()

        if writer.status != .completed {
            throw VideoError.writeFailed(url, writer.error)
        }
    }
}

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
