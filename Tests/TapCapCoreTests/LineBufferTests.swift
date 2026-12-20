//
//  LineBufferTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import TapCapCore

struct LineBufferTests {

    // A pipe delivers whatever has been written so far, which can end anywhere, even inside a
    // character.
    @Test func linesSplitAcrossPiecesAreWhole() {
        var buffer = LineBuffer()
        let bytes = Data("first\nsé".utf8)
        let start = buffer.lines(adding: bytes.dropLast())
        let end = buffer.lines(adding: bytes.suffix(1) + Data("cond\n\nla".utf8))
        let rest = buffer.rest()
        let nothing = buffer.rest()

        #expect(start == ["first"])
        #expect(end == ["sécond", ""])
        #expect(rest == "la")
        #expect(nothing == nil)
    }
}
