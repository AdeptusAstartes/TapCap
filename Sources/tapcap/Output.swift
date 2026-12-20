//
//  Output.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import Foundation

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
            self.emit(event: .warning(text))
        } else {
            self.write(text: "Warning: \(text)\n", to: .standardError)
        }
    }

    func fail(text: String) {
        if self.json {
            self.emit(event: .error(text))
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
            self.emit(event: .progress(Double(percent) / 100))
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

    /// An event for the app. Not printed without `--json`.
    func emit(event: CommandEvent) {
        if self.json, let line = try? event.encoded() {
            self.write(text: line + "\n", to: .standardOutput)
        }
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
