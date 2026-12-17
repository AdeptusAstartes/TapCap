//
//  Take.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// Adept's record of a take, saved as the hidden `.take.json` in the take's folder.
public struct TakeRecord: Equatable, Codable, Sendable {

    /// The record's format version (1 if missing). Raise it, and upgrade older records in
    /// `Take.load`, whenever the record itself is renamed or restructured.
    public var format: Int = Take.formatVersion

    public var adeptFile: String

    /// What ran the take; nil in takes from before XCUITest, which were all Maestro.
    public var runner: RunnerKind?

    /// The Maestro flow's path, or for a UI test, the project's path.
    public var flow: String

    /// For a UI test: the test, class or target run.
    public var test: String?

    public var device: SimulatorDevice

    /// Video pixels per screen point.
    public var scale: Double

    /// The wall-clock moment that is time 0 in `recording.mov`.
    public var recordingStart: Date

    /// Maestro's driver log, read again on export while it still exists (Maestro deletes its
    /// output after 14 days).
    public var driverLog: String?

    /// The touches read from the driver log at the end of the take, used once the log is gone.
    public var touches: [Touch]

    /// Nil if the take was stopped before the flow finished.
    public var passed: Bool?

    /// The runner's version: Maestro's, or for a UI test, Xcode's.
    public var maestroVersion: String
    public var xcodeVersion: String
    public var adeptVersion: String

    /// The Adept file's settings when the take was recorded. A record only: exports use the
    /// Adept file as it is now. Nil if a saved copy couldn't be read, which never stops the
    /// take from loading.
    public var settings: AdeptSettings?

    /// The settings `touches.mov` and `preview.mp4` were last written with; nil before any export.
    public var exportedSettings: AdeptSettings?
}

public enum TakeError: Error, CustomStringConvertible {
    case noTakes(URL)
    case notATake(URL)
    case interrupted(URL)
    case newerFormat(URL, Int)
    case damaged(URL, String)

    public var description: String {
        switch self {
        case .noTakes(let folder):
            return "There are no takes in \(folder.path) yet."

        case .notATake(let folder):
            return "\(folder.path) isn't a take (it has no .take.json)."

        case .interrupted:
            return "It was interrupted before Adept saved it, so its touches weren't recorded."

        case .newerFormat(_, let format):
            return "It was made by a newer version of Adept (take format \(format)). Update Adept to use it."

        case .damaged(_, let detail):
            return "Its record (.take.json) is damaged: \(detail)"
        }
    }
}

/// A take's videos.
public enum TakeVideo: String, CaseIterable, Sendable {

    /// The simulator recording, untouched.
    case recording

    /// The touches alone, on transparency (ProRes 4444 with alpha), to lay over the recording in
    /// a video editor.
    case touchOverlay

    /// The recording with the touches drawn in.
    case combined

    public var title: String {
        switch self {
        case .recording:
            return "Recording"

        case .touchOverlay:
            return "Touch Overlay"

        case .combined:
            return "Combined"
        }
    }

    public var fileName: String {
        switch self {
        case .recording:
            return "recording.mov"

        case .touchOverlay:
            return "touch-overlay.mov"

        case .combined:
            return "combined.mp4"
        }
    }

    /// The name the file had in take format 1, if it was different.
    var formatOneFileName: String? {
        switch self {
        case .recording:
            return nil

        case .touchOverlay:
            return "touches.mov"

        case .combined:
            return "preview.mp4"
        }
    }
}

/// A folder that looks like a take but can't be read, and why. Listed rather than hidden, so it
/// can be found and dealt with.
public struct UnreadableTake: Equatable, Sendable {
    public var folder: URL
    public var reason: String

    public var name: String {
        return self.folder.lastPathComponent
    }
}

/// A take: one folder holding its recording and `.take.json`, and once rendered, its touch
/// overlay and combined video (see `TakeVideo`).
public struct Take: Equatable, Sendable {
    public static let recordFileName = ".take.json"
    /// 2: the rendered videos are `touch-overlay.mov` and `combined.mp4` (they were
    /// `touches.mov` and `preview.mp4`).
    public static let formatVersion = 2

    /// ISO 8601 with fractions of a second: the recording's start is the sync point, so it
    /// can't be rounded to the second.
    static let dateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    public var folder: URL
    public var record: TakeRecord

    public var recordingURL: URL {
        return self.url(of: .recording)
    }

    public var touchOverlayURL: URL {
        return self.url(of: .touchOverlay)
    }

    public var combinedURL: URL {
        return self.url(of: .combined)
    }

    public var isExported: Bool {
        return FileManager.default.fileExists(atPath: self.touchOverlayURL.path) && FileManager.default.fileExists(atPath: self.combinedURL.path)
    }

    public func url(of video: TakeVideo) -> URL {
        return self.folder.appendingPathComponent(video.fileName)
    }

    public var name: String {
        return self.folder.lastPathComponent
    }

    public init(folder: URL, record: TakeRecord) {
        self.folder = folder
        self.record = record
    }

    /// Reads a take. Records from older versions are upgraded; a saved copy of the settings
    /// that can't be read is dropped rather than failing the take, since rendering doesn't use it.
    public static func load(folder: URL) throws -> Take {
        let url = folder.appendingPathComponent(Self.recordFileName)

        guard let data = try? Data(contentsOf: url) else {
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent("recording.mov").path) {
                throw TakeError.interrupted(folder)
            }

            throw TakeError.notATake(folder)
        }

        guard var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw TakeError.damaged(folder, "it isn't valid JSON.")
        }

        let format = object["format"] as? Int ?? 1

        if format > Self.formatVersion {
            throw TakeError.newerFormat(folder, format)
        }

        if format < 2 {
            Self.renameFormatOneVideos(folder: folder)
        }

        object["format"] = Self.formatVersion

        for key in ["settings", "exportedSettings"] {
            object[key] = Self.readableSettings(object: object[key])
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            return try Date(text, strategy: Self.dateFormat)
        }

        let take: Take

        do {
            let upgraded = try JSONSerialization.data(withJSONObject: object)
            take = Take(folder: folder, record: try decoder.decode(TakeRecord.self, from: upgraded))
        } catch {
            throw TakeError.damaged(folder, String(describing: error))
        }

        // Save an upgraded record, so the upgrade happens once.
        if format < Self.formatVersion {
            try? take.save()
        }

        return take
    }

    // Format 1 named the rendered videos touches.mov and preview.mp4.
    private static func renameFormatOneVideos(folder: URL) {
        let manager = FileManager.default

        for video in TakeVideo.allCases {
            guard let oldName = video.formatOneFileName else {
                continue
            }

            let old = folder.appendingPathComponent(oldName)
            let new = folder.appendingPathComponent(video.fileName)

            if manager.fileExists(atPath: old.path) && !manager.fileExists(atPath: new.path) {
                try? manager.moveItem(at: old, to: new)
            }
        }
    }

    // A saved copy of the settings, upgraded and filled in, or nil if it still can't be read.
    private static func readableSettings(object: Any?) -> Any? {
        guard let settings = object as? [String: Any] else {
            return nil
        }

        let filledIn = AdeptFile.filledIn(settings: settings)

        guard let data = try? JSONSerialization.data(withJSONObject: filledIn),
              (try? JSONDecoder().decode(AdeptSettings.self, from: data)) != nil else {
            return nil
        }

        return filledIn
    }

    public func save() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(Self.dateFormat))
        }

        try encoder.encode(self.record).write(to: self.folder.appendingPathComponent(Self.recordFileName), options: .atomic)
    }

    /// The takes in a folder, newest first.
    public static func list(in folder: URL) -> [Take] {
        return Self.scan(folder: folder).takes
    }

    /// The takes in a folder, newest first, and the folders that look like takes but can't be
    /// read, with the reason.
    public static func scan(folder: URL) -> (takes: [Take], unreadable: [UnreadableTake]) {
        let folders = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var takes: [Take] = []
        var unreadable: [UnreadableTake] = []

        for candidate in folders {
            if !Self.looksLikeTake(folder: candidate) {
                continue
            }

            do {
                takes.append(try Self.load(folder: candidate))
            } catch {
                unreadable.append(UnreadableTake(folder: candidate, reason: String(describing: error)))
            }
        }

        let sortedTakes = takes.sorted { first, second in
            return first.record.recordingStart > second.record.recordingStart
        }
        let sortedUnreadable = unreadable.sorted { first, second in
            return first.name > second.name
        }

        return (sortedTakes, sortedUnreadable)
    }

    /// Whether a folder is a take, readable or not: it has a record or a recording.
    public static func looksLikeTake(folder: URL) -> Bool {
        let manager = FileManager.default
        return manager.fileExists(atPath: folder.appendingPathComponent(Self.recordFileName).path)
            || manager.fileExists(atPath: folder.appendingPathComponent("recording.mov").path)
    }

    /// Moves a take folder to the Trash (not deleted outright, so it can be put back), even one
    /// that can't be read.
    public static func moveToTrash(folder: URL) throws {
        guard Self.looksLikeTake(folder: folder) else {
            throw TakeError.notATake(folder)
        }

        try FileManager.default.trashItem(at: folder, resultingItemURL: nil)
    }

    /// A new, empty take folder named for the moment: `yyyy-MM-dd HH.mm.ss`.
    static func makeFolder(in takesFolder: URL, date: Date) throws -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        var folder = takesFolder.appendingPathComponent(formatter.string(from: date))
        var suffix = 2

        while FileManager.default.fileExists(atPath: folder.path) {
            folder = takesFolder.appendingPathComponent("\(formatter.string(from: date)) \(suffix)")
            suffix += 1
        }

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
