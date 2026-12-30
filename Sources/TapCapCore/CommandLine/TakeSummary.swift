//
//  TakeSummary.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// What a list of takes shows about one: enough for the app's sidebar, without its touches.
public struct TakeSummary: Codable, Equatable, Identifiable, Sendable {

    /// The take folder's path.
    public var folder: String
    public var recordingStart: Date

    /// Which copy of another take this is, from 1; nil for an original.
    public var copyNumber: Int?

    /// In seconds; nil for takes from before it was saved.
    public var duration: Double?

    public var device: String
    public var passed: Bool?
    public var touches: Int
    public var isExported: Bool

    /// What the take's videos were last rendered with, so the app can tell they're out of date.
    public var exportedSettings: TapCapSettings?

    /// Whether its flow had a beat, so its original combined video can have a click track.
    public var hasBeat: Bool

    /// What there is to warn about: see `Take.warnings`.
    public var warnings: [String]?

    public var id: String {
        return self.folder
    }

    public var folderURL: URL {
        return URL(fileURLWithPath: self.folder)
    }

    public init(take: Take) {
        self.folder = take.folder.path
        self.recordingStart = take.record.recordingStart
        self.copyNumber = take.copyNumber
        self.duration = take.record.duration
        self.device = take.record.device.name
        self.passed = take.record.passed
        self.touches = take.record.touches.count
        self.isExported = take.isExported
        self.exportedSettings = take.record.exportedSettings
        self.hasBeat = take.record.beat != nil
        self.warnings = take.warnings
    }

    /// What the test printed during the take, line by line; empty if it printed nothing.
    public func savedOutput() -> [String] {
        let url = self.folderURL.appendingPathComponent(Take.outputFileName)

        guard let text = try? String(contentsOf: url, encoding: .utf8), !text.isEmpty else {
            return []
        }

        return text.split(separator: "\n", omittingEmptySubsequences: false).dropLast(text.hasSuffix("\n") ? 1 : 0).map { line in
            return String(line)
        }
    }

    /// The sizes it was last rendered at besides its own. One that was turned off since keeps its older videos in the
    /// take's folder, but isn't here.
    public var outputs: [VideoOutput] {
        return (self.exportedSettings?.outputs ?? []).filter { output in
            return self.has(video: .combined, output: output)
        }
    }

    /// A video, at the size it was recorded or an output's.
    public func url(of video: TakeVideo, output: VideoOutput? = nil) -> URL {
        return Take.videoFolder(take: self.folderURL, output: output).appendingPathComponent(video.fileName)
    }

    /// Whether a video has been written (the recording always has; the others once rendered).
    public func has(video: TakeVideo, output: VideoOutput? = nil) -> Bool {
        return FileManager.default.fileExists(atPath: self.url(of: video, output: output).path)
    }
}
