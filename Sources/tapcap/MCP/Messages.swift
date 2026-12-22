//
//  Messages.swift
//  TapCap
//
//  Created on 12/22/26.
//

import Synchronization

/// Lines of text gathered from any thread.
final class Messages: Sendable {
    private let lines = Mutex<[String]>([])

    var all: [String] {
        return self.lines.withLock { lines in
            return lines
        }
    }

    func add(text: String) {
        self.lines.withLock { lines in
            lines.append(text)
        }
    }
}
