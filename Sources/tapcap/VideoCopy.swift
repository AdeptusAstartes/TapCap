//
//  VideoCopy.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import Foundation

/// A copy of a finished video, saved where someone asked: rendering a take again replaces its videos, so this is how
/// to keep the same take in several styles. Shared by `tapcap overlay` and the MCP server.
struct VideoCopy {
    var destination: URL

    /// The extra video to copy, or nil for the one at the recording's size.
    var output: VideoOutput?

    /// Finds a mistake before the video is rendered, which can take a while. Nothing is ever replaced.
    func check(settings: TapCapSettings) throws {
        if self.destination.pathExtension.lowercased() != "mp4" {
            throw CLIError.notAVideoName(self.destination)
        }

        if FileManager.default.fileExists(atPath: self.destination.path) {
            throw CLIError.copyExists(self.destination)
        }

        if let output = self.output, !settings.outputs.contains(output) {
            throw CLIError.outputNotMade(output)
        }
    }

    func save(take: Take) throws {
        let video = take.url(of: .combined, output: self.output)

        guard take.has(video: .combined, output: self.output) else {
            throw CLIError.noVideo(video)
        }

        try FileManager.default.createDirectory(at: self.destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: video, to: self.destination)
    }
}
