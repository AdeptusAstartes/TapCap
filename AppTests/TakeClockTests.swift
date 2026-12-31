//
//  TakeClockTests.swift
//  TapCap
//
//  Created on 12/29/26.
//

import Foundation
import Testing
@testable import TapCap

struct TakeClockTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func countsFromTheStart() {
        let clock = TakeClock(start: self.start)
        #expect(clock.elapsed(at: self.start) == 0)
        #expect(clock.elapsed(at: self.start.addingTimeInterval(21)) == 21)
    }

    /// Time spent paused isn't counted, and stopping twice, as when a paused preview is stopped, changes nothing.
    @Test func timePausedIsNotCounted() {
        var clock = TakeClock(start: self.start)
        clock.stop(at: self.start.addingTimeInterval(10))
        clock.stop(at: self.start.addingTimeInterval(30))
        #expect(clock.elapsed(at: self.start.addingTimeInterval(40)) == 10)

        clock.resume(at: self.start.addingTimeInterval(60))
        #expect(clock.elapsed(at: self.start.addingTimeInterval(65)) == 15)
    }
}
