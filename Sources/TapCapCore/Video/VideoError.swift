//
//  VideoError.swift
//  TapCap
//
//  Created on 12/17/26.
//

import AVFoundation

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

extension AVAssetWriter {

    /// Waits until `input` takes more. A writer that has failed never takes more, so this throws its error
    /// rather than waiting forever.
    func waitUntilReady(input: AVAssetWriterInput, url: URL) async throws {
        while !input.isReadyForMoreMediaData {
            try self.checkWriting(url: url)
            try await Task.sleep(for: .milliseconds(2))
        }
    }

    /// Throws the writer's error if it has failed or been cancelled.
    func checkWriting(url: URL) throws {
        if self.status == .failed || self.status == .cancelled {
            throw VideoError.writeFailed(url, self.error)
        }
    }
}
