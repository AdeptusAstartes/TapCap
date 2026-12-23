//
//  LineBuffer.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Splits a stream of bytes, arriving in pieces, into lines.
public struct LineBuffer: Sendable {

    // The end of the last piece, when it stopped partway through a line.
    private var partial = Data()

    public init() {
    }

    /// The lines completed by more data.
    public mutating func lines(adding data: Data) -> [String] {
        self.partial.append(data)

        guard let lastNewline = self.partial.lastIndex(of: 10) else {
            return []
        }

        let lines = self.partial[..<lastNewline].split(separator: 10, omittingEmptySubsequences: false).map { line in
            return String(decoding: line, as: UTF8.self)
        }

        self.partial.removeSubrange(...lastNewline)
        return lines
    }

    /// What's left once the stream ends: a last line with no newline, or nil.
    public mutating func rest() -> String? {
        defer {
            self.partial.removeAll()
        }

        return self.partial.isEmpty ? nil : String(decoding: self.partial, as: UTF8.self)
    }
}
