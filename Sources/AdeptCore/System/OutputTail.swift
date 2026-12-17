//
//  OutputTail.swift
//  Adept
//
//  Created on 12/17/26.
//

import Foundation

/// The last lines of a process's output, for an error message.
final class OutputTail: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    private var lastStep: String?

    /// Whether a build step differs from the last one, remembering it.
    func isNew(step: String) -> Bool {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        let isNew = step != self.lastStep
        self.lastStep = step
        return isNew
    }

    func add(line: String) {
        self.lock.lock()
        self.lines.append(line)

        if self.lines.count > 20 {
            self.lines.removeFirst()
        }

        self.lock.unlock()
    }

    func text() -> String {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.lines.joined(separator: "\n")
    }
}
