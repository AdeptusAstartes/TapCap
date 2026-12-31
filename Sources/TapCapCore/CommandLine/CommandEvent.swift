//
//  CommandEvent.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// What `tapcap --json` prints, one event per line. The app runs the bundled CLI and reads these, so
/// both sides share this type and the compiler keeps them in step. Nothing else reads them: the
/// format isn't documented, and can change with any version.
public enum CommandEvent: Codable, Sendable {

    // While a take runs (see `TakeEvent`).
    case phase(TakePhase)
    case recordingStarted(Date)
    case output(String)
    case touch(Touch, id: Int)

    /// Rendering progress, 0 to 1.
    case progress(Double)

    // While tests are listed.
    /// The files and folders whose changes may change the tests. Comes before anything is built.
    case watch([URL])

    /// The saved list can't be used, so the tests are being built.
    case building

    /// What the build is doing now.
    case buildStep(String)

    // How a command ends.
    /// `passed` is nil for a take that was stopped.
    case recorded(folder: URL, passed: Bool?)

    /// A preview, which leaves no take. `passed` is nil if it was stopped.
    case previewed(passed: Bool?)

    /// Each take moved to the Trash, and where it is there, so the app can put it back (Undo).
    case deleted([TrashedTake])
    case takes([TakeSummary], unreadable: [UnreadableTake])
    case schemes([String])
    case tests([String])

    // Any command.
    case warning(String)
    case error(String)

    /// What happened during a take, as an event.
    public init(event: TakeEvent) {
        switch event {
        case .phase(let phase):
            self = .phase(phase)

        case .recordingStarted(let time):
            self = .recordingStarted(time)

        case .output(let line):
            self = .output(line)

        case .touch(let touch, let id):
            self = .touch(touch, id: id)

        case .warning(let text):
            self = .warning(text)

        case .progress(let fraction):
            self = .progress(fraction)
        }
    }

    /// Dates keep their milliseconds: a recording's start is what its touches are timed from.
    private static let dateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    /// The event as one line of JSON, without the newline.
    public func encoded() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(Self.dateFormat))
        }

        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }

    /// The event in a line of output, or nil if the line isn't one.
    public static func decode(line: String) -> CommandEvent? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            return try Date(text, strategy: Self.dateFormat)
        }

        return try? decoder.decode(CommandEvent.self, from: Data(line.utf8))
    }
}

/// A take moved to the Trash: where it was, and where it is now.
public struct TrashedTake: Equatable, Codable, Sendable {
    public var folder: String
    public var trashed: String

    public init(folder: URL, trashed: URL) {
        self.folder = folder.path
        self.trashed = trashed.path
    }
}
