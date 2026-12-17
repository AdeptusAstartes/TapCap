//
//  Output.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import Foundation

/// One line of `--json` output. Only the app reads these; fields that don't apply are left out.
struct JSONEvent: Encodable {
    var event: String
    var phase: String?
    var line: String?
    var touch: Touch?

    /// For "tests": a project's schemes, or a scheme's tests.
    var schemes: [String]?
    var tests: [String]?

    /// For "watch": the files and folders whose changes may change the tests.
    var watch: [String]?

    /// For "touch": the touch's ID. A touch is sent again with the same ID as more of it is read.
    var touchID: Int?
    var progress: Double?
    var message: String?
    var take: String?
    var passed: Bool?
    var touches: Int?
    var files: [String]?
    var devices: [SimulatorDevice]?
    var takes: [JSONTake]?

    /// For "takes": folders that look like takes but can't be read.
    var unreadableTakes: [JSONUnreadableTake]?

    /// For "recordingStarted": the moment, with milliseconds.
    var time: Date?
}

/// A take in `list --json`.
struct JSONTake: Encodable {
    var folder: String
    var recordingStart: Date
    var device: String
    var passed: Bool?
    var touches: Int
    var exported: Bool

    /// What the take's videos were last exported with, so the app can tell they're out of date.
    var exportedSettings: AdeptSettings?
}

/// A take in `list --json` that can't be read, and why.
struct JSONUnreadableTake: Encodable {
    var folder: String
    var reason: String
}

/// Prints for people, or as one JSON object per line for the app (`--json`).
final class Output: @unchecked Sendable {
    let json: Bool
    private let lock = NSLock()
    private var progressShown = false
    private var lastPercent = -1

    init(json: Bool) {
        self.json = json
    }

    /// A line for people. Not printed with `--json`.
    func say(text: String) {
        if !self.json {
            self.write(text: text + "\n", to: .standardOutput)
        }
    }

    func warn(text: String) {
        if self.json {
            self.emit(event: JSONEvent(event: "warning", message: text))
        } else {
            self.write(text: "Warning: \(text)\n", to: .standardError)
        }
    }

    func fail(text: String) {
        if self.json {
            self.emit(event: JSONEvent(event: "error", message: text))
        } else {
            self.write(text: "Error: \(text)\n", to: .standardError)
        }
    }

    /// A rendering progress line that rewrites itself.
    func progress(label: String, fraction: Double) {
        let percent = Int((fraction * 100).rounded(.down))
        let changed = self.lock.withLock {
            let changed = percent != self.lastPercent || !self.progressShown
            self.lastPercent = percent
            self.progressShown = true
            return changed
        }

        if !changed {
            return
        }

        if self.json {
            self.emit(event: JSONEvent(event: "progress", progress: Double(percent) / 100))
        } else {
            self.write(text: "\r\(label) \(percent)%", to: .standardOutput)
        }
    }

    /// Ends a progress line.
    func endProgress() {
        let shown = self.lock.withLock {
            let shown = self.progressShown
            self.progressShown = false
            return shown
        }

        if shown && !self.json {
            self.write(text: "\n", to: .standardOutput)
        }
    }

    func emit(event: JSONEvent) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }

        encoder.outputFormatting = [.withoutEscapingSlashes]

        guard let data = try? encoder.encode(event) else {
            return
        }

        self.write(text: String(decoding: data, as: UTF8.self) + "\n", to: .standardOutput)
    }

    /// Written straight to the file handle, so the app sees each line as it happens even
    /// though standard output is a pipe.
    private func write(text: String, to handle: FileHandle) {
        self.lock.withLock {
            handle.write(Data(text.utf8))
        }
    }
}

/// Errors the CLI reports itself (already printed), so it can just exit.
struct ReportedError: Error {
}
