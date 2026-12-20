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
        var lines: [String] = []

        while let newline = self.partial.firstIndex(of: 10) {
            lines.append(String(decoding: self.partial[self.partial.startIndex..<newline], as: UTF8.self))
            self.partial.removeSubrange(self.partial.startIndex...newline)
        }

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
