//
//  Take.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// Adept's record of a take, saved as the hidden `.take.json` in the take's folder.
public struct TakeRecord: Equatable, Codable, Sendable {
    public var adeptFile: String
    public var flow: String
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

    public var maestroVersion: String
    public var xcodeVersion: String
    public var adeptVersion: String

    /// The Adept file's settings when the take was recorded. A record only: exports use the
    /// Adept file as it is now.
    public var settings: AdeptSettings

    /// The settings `touches.mov` and `preview.mp4` were last written with; nil before any export.
    public var exportedSettings: AdeptSettings?
}

public enum TakeError: Error, CustomStringConvertible {
    case noTakes(URL)
    case notATake(URL)

    public var description: String {
        switch self {
        case .noTakes(let folder):
            return "There are no takes in \(folder.path) yet."

        case .notATake(let folder):
            return "\(folder.path) isn't a take (it has no .take.json)."
        }
    }
}

/// A take: one folder holding `recording.mov`, `.take.json`, and once exported, `touches.mov`
/// and `preview.mp4`.
public struct Take: Equatable, Sendable {
    public static let recordFileName = ".take.json"

    /// ISO 8601 with fractions of a second: the recording's start is the sync point, so it
    /// can't be rounded to the second.
    static let dateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    public var folder: URL
    public var record: TakeRecord

    public var recordingURL: URL {
        return self.folder.appendingPathComponent("recording.mov")
    }

    public var overlayURL: URL {
        return self.folder.appendingPathComponent("touches.mov")
    }

    public var previewURL: URL {
        return self.folder.appendingPathComponent("preview.mp4")
    }

    public var isExported: Bool {
        return FileManager.default.fileExists(atPath: self.overlayURL.path) && FileManager.default.fileExists(atPath: self.previewURL.path)
    }

    public var name: String {
        return self.folder.lastPathComponent
    }

    public init(folder: URL, record: TakeRecord) {
        self.folder = folder
        self.record = record
    }

    public static func load(folder: URL) throws -> Take {
        let url = folder.appendingPathComponent(Self.recordFileName)

        guard let data = try? Data(contentsOf: url) else {
            throw TakeError.notATake(folder)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            return try Date(text, strategy: Self.dateFormat)
        }

        return Take(folder: folder, record: try decoder.decode(TakeRecord.self, from: data))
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

    /// Moves the take's folder to the Trash (not deleted outright, so it can be put back).
    public func moveToTrash() throws {
        try FileManager.default.trashItem(at: self.folder, resultingItemURL: nil)
    }

    /// The takes in a folder, newest first.
    public static func list(in folder: URL) -> [Take] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var takes: [Take] = []

        for candidate in folders {
            if let take = try? Self.load(folder: candidate) {
                takes.append(take)
            }
        }

        return takes.sorted { first, second in
            return first.record.recordingStart > second.record.recordingStart
        }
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
