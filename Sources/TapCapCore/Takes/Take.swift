//
//  Take.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation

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
            return "It was interrupted before TapCap saved it, so its touches weren't recorded."

        case .newerFormat(_, let format):
            return "It was made by a newer version of TapCap (take format \(format)). Update TapCap to use it."

        case .damaged(_, let detail):
            return "Its record (.take.json) is damaged: \(detail)"
        }
    }
}

/// A folder that looks like a take but can't be read, and why. Listed rather than hidden, so it
/// can be found and dealt with.
public struct UnreadableTake: Codable, Equatable, Identifiable, Sendable {
    public var folder: URL
    public var reason: String

    public var id: URL {
        return self.folder
    }

    public var name: String {
        return self.folder.lastPathComponent
    }
}

/// A take: a folder holding `.take.json` and the take's videos (see `TakeVideo`). They're in `Original`, at the
/// size they were recorded, and in a folder for each output the project asks for (see `VideoOutput`), at that
/// output's size. Each folder has all three: the recording, the touch overlay, and the combined video.
public struct Take: Equatable, Sendable {
    public static let recordFileName = ".take.json"

    /// Everything the test (and its build) printed during the take, as it printed it.
    public static let outputFileName = "output.log"

    /// 2: the rendered videos are `touch-overlay.mov` and `combined.mp4` (they were
    /// `touches.mov` and `preview.mp4`).
    ///
    /// 3: `runnerVersion` and `deviceToolVersion` (they were `maestroVersion` and `xcodeVersion`,
    /// which is wrong for UI tests and Android).
    ///
    /// 4: the videos are in `Original` (they were beside `.take.json`), with a folder for each output.
    public static let formatVersion = 4

    /// The folder for the videos at the size they were recorded.
    public static let originalFolderName = "Original"

    /// ISO 8601 with fractions of a second: the recording's start is the sync point, so it
    /// can't be rounded to the second.
    static let dateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    public var folder: URL
    public var record: TakeRecord

    /// Which copy of another take in its folder this is, from 1; nil for an original. Worked out by `scan`, not saved.
    public var copyNumber: Int?

    /// What there is to warn about: what went wrong while it was recorded, and what's wrong with the videos it was
    /// last rendered to.
    public var warnings: [String] {
        let platform = self.record.device.platform ?? .iOS
        let outputs = self.isExported ? self.record.exportedSettings?.outputs ?? [] : []

        let aboutVideos = outputs.compactMap { output -> String? in
            guard output.isMade(platform: platform), let duration = self.record.duration else {
                return nil
            }

            return output.lengthWarning(duration: duration)
        }

        return (self.record.warnings ?? []) + aboutVideos
    }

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
        return self.has(video: .touchOverlay) && self.has(video: .combined)
    }

    public var name: String {
        return self.folder.lastPathComponent
    }

    public init(folder: URL, record: TakeRecord) {
        self.folder = folder
        self.record = record
    }

    /// A video, at the size it was recorded or an output's.
    public func url(of video: TakeVideo, output: VideoOutput? = nil) -> URL {
        return Self.videoFolder(take: self.folder, output: output).appendingPathComponent(video.fileName)
    }

    /// Whether a video has been written (the recording always has; the others once rendered).
    public func has(video: TakeVideo, output: VideoOutput? = nil) -> Bool {
        return FileManager.default.fileExists(atPath: self.url(of: video, output: output).path)
    }

    /// The folder with a take's videos at the size they were recorded (no output) or an output's.
    public static func videoFolder(take folder: URL, output: VideoOutput?) -> URL {
        return folder.appendingPathComponent(output?.folderName ?? Self.originalFolderName)
    }

    /// Reads a take. Records from older versions are upgraded; a saved copy of the settings
    /// that can't be read is dropped rather than failing the take, since rendering doesn't use it.
    public static func load(folder: URL) throws -> Take {
        let url = folder.appendingPathComponent(Self.recordFileName)

        guard let data = try? Data(contentsOf: url) else {
            if Self.hasRecording(folder: folder) {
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

        if format < 4 {
            Self.moveVideosIntoOriginal(folder: folder)
        }

        if format < 3 {
            for (old, new) in [("maestroVersion", "runnerVersion"), ("xcodeVersion", "deviceToolVersion")] {
                if let value = object.removeValue(forKey: old) {
                    object[new] = value
                }
            }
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

        var take: Take

        do {
            let upgraded = try JSONSerialization.data(withJSONObject: object)
            take = Take(folder: folder, record: try decoder.decode(TakeRecord.self, from: upgraded))
        } catch {
            throw TakeError.damaged(folder, String(describing: error))
        }

        // TapCap 1.0.0 and earlier saved this one, which `warnings` works out now.
        take.record.warnings?.removeAll { warning in
            return warning.hasPrefix("The App Store preview is ")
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

    // Up to format 3, the videos were beside .take.json.
    private static func moveVideosIntoOriginal(folder: URL) {
        let manager = FileManager.default
        let original = Self.videoFolder(take: folder, output: nil)
        try? manager.createDirectory(at: original, withIntermediateDirectories: true)

        for video in TakeVideo.allCases {
            let old = folder.appendingPathComponent(video.fileName)
            let new = original.appendingPathComponent(video.fileName)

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

        let filledIn = TapCapFileParser.filledIn(settings: settings)

        guard let data = try? JSONSerialization.data(withJSONObject: filledIn),
              (try? JSONDecoder().decode(TapCapSettings.self, from: data)) != nil else {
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
        // Only the names are read, and the paths made from the folder as it was given: listing URLs
        // resolves symlinks, and a take's path has to match the one it was recorded with.
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var takes: [Take] = []
        var unreadable: [UnreadableTake] = []

        for name in names {
            let candidate = folder.appendingPathComponent(name)

            if !Self.looksLikeTake(folder: candidate) {
                continue
            }

            do {
                takes.append(try Self.load(folder: candidate))
            } catch {
                unreadable.append(UnreadableTake(folder: candidate, reason: String(describing: error)))
            }
        }

        let sortedTakes = Self.numberingCopies(takes: takes)
        let sortedUnreadable = unreadable.sorted { first, second in
            return first.name > second.name
        }

        return (sortedTakes, sortedUnreadable)
    }

    /// Sorts takes newest first, with each one's copies under it, numbered.
    ///
    /// Takes whose recordings started at the same thousandth of a second are copies of one take, whatever their folders
    /// are called. The original is the one that was put in the folder first: the Finder gives a copy its original's
    /// creation date, but not its Date Added.
    private static func numberingCopies(takes: [Take]) -> [Take] {
        let groups = Dictionary(grouping: takes) { take in
            return take.record.recordingStart
        }

        return groups.sorted { first, second in
            return first.key > second.key
        }.flatMap { group in
            let oldestFirst = group.value.map { take in
                return (take: take, added: Self.dateAdded(folder: take.folder))
            }.sorted { first, second in
                if first.added == second.added {
                    return first.take.name < second.take.name
                }

                return first.added < second.added
            }

            return oldestFirst.enumerated().map { index, item in
                var take = item.take
                take.copyNumber = index == 0 ? nil : index
                return take
            }
        }
    }

    /// When a folder was put where it is. Disks that don't keep that give every folder the same date.
    private static func dateAdded(folder: URL) -> Date {
        let values = try? folder.resourceValues(forKeys: [.addedToDirectoryDateKey])
        return values?.addedToDirectoryDate ?? .distantPast
    }

    /// Whether a folder is a take, readable or not: it has a record or a recording.
    public static func looksLikeTake(folder: URL) -> Bool {
        return FileManager.default.fileExists(atPath: folder.appendingPathComponent(Self.recordFileName).path) || Self.hasRecording(folder: folder)
    }

    // A recording where this version puts it, or where takes up to format 3 did.
    private static func hasRecording(folder: URL) -> Bool {
        let name = TakeVideo.recording.fileName
        let manager = FileManager.default
        return manager.fileExists(atPath: Self.videoFolder(take: folder, output: nil).appendingPathComponent(name).path)
            || manager.fileExists(atPath: folder.appendingPathComponent(name).path)
    }

    /// Moves a take folder to the Trash (not deleted outright, so it can be put back), even one
    /// that can't be read. Returns where it is in the Trash, so it can be put back.
    @discardableResult
    public static func moveToTrash(folder: URL) throws -> URL {
        guard Self.looksLikeTake(folder: folder) else {
            throw TakeError.notATake(folder)
        }

        var trashed: NSURL?
        try FileManager.default.trashItem(at: folder, resultingItemURL: &trashed)
        return (trashed as URL?) ?? folder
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
