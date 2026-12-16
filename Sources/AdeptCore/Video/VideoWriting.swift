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

    public init(width: Int, height: Int, duration: Double) {
        self.width = width
        self.height = height
        self.duration = duration
    }

    public static func load(url: URL) async throws -> VideoInfo {
        let asset = AVURLAsset(url: url)

        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw VideoError.noVideoTrack(url)
        }

        let size = try await track.load(.naturalSize)
        let duration = try await asset.load(.duration)
        return VideoInfo(width: Int(size.width), height: Int(size.height), duration: duration.seconds)
    }
}

/// What both writers share: one video input fed from a pool of Metal-compatible BGRA buffers.
struct FrameWriter {
    let url: URL
    let writer: AVAssetWriter
    let input: AVAssetWriterInput
    let adaptor: AVAssetWriterInputPixelBufferAdaptor

    init(url: URL, fileType: AVFileType, settings: [String: Any], width: Int, height: Int) throws {
        try? FileManager.default.removeItem(at: url)

        self.url = url
        writer = try AVAssetWriter(outputURL: url, fileType: fileType)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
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
