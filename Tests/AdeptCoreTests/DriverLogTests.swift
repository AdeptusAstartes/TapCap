//
//  DriverLogTests.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation
import Testing
@testable import AdeptCore

struct DriverLogTests {

    // Real lines from a Maestro 2.14.0 run: a swipe, a tap, typing and an erase, with the
    // untimestamped "t = ..." duplicates and other noise around them.
    var sampleEvents: [DriverLogEvent] {
        get throws {
            let url = try #require(Bundle.module.url(forResource: "driver-sample", withExtension: "log", subdirectory: "Fixtures"))
            return try DriverLog.events(at: url)
        }
    }

    /// A UTC time with microseconds, for comparing against the log's local times.
    func utc(text: String, microseconds: Int) throws -> Date {
        let whole = try #require(ISO8601DateFormatter().date(from: text))
        return whole.addingTimeInterval(Double(microseconds) / 1_000_000)
    }

    @Test func readsEveryEventInOrder() throws {
        let kinds = try sampleEvents.map(\.kind)

        #expect(kinds == [
            .swipe(from: ScreenPoint(x: 201, y: 672), to: ScreenPoint(x: 201, y: 314), duration: 1.2),
            .tap(ScreenPoint(x: 52, y: 822)),
            .textInput("A"),
            .textInput("va"),
            .textInput("t"),
            .textInput("\u{7F}")
        ])
    }

    @Test func keepsMicrosecondTimesAndTheTimeZone() throws {
        let events = try sampleEvents

        // 12:20:02.490604-0500 is 17:20:02.490604 UTC.
        let swipeTime = try utc(text: "2026-12-14T17:20:02Z", microseconds: 490_604)
        #expect(abs(events[0].time.timeIntervalSince(swipeTime)) < 0.000_001)

        let tapTime = try utc(text: "2026-12-14T17:20:13Z", microseconds: 386_212)
        #expect(abs(events[1].time.timeIntervalSince(tapTime)) < 0.000_001)
    }

    @Test func readsTheRunnerProcessID() throws {
        for event in try sampleEvents {
            #expect(event.processID == 22308)
        }
    }

    @Test func ignoresTapTimingAndUntimestampedDuplicates() {
        let text = """
            2026-12-14 12:20:13.721796-0500 maestro-driver-iosUITests-Runner[22308:2551187] Tapping took 0.33427107334136963
                t =    18.42s Swipe (v2) from (201.0, 672.0) to (201.0, 314.0) with 1.2 duration
            2026-12-14 12:21:43.247348-0500 maestro-driver-iosUITests-Runner[22308:2551187] [InputTextRouteHandler] Text input duration took 1.029848
            """

        #expect(DriverLog.events(in: text).isEmpty)
    }

    @Test func decodesSeveralDeletes() {
        let text = "2026-12-14 12:21:56.638914-0500 maestro-driver-iosUITests-Runner[22308:2551187] [TextInputHelper] remaining text: \\^?\\^?"

        #expect(DriverLog.events(in: text).map(\.kind) == [.textInput("\u{7F}\u{7F}")])
    }

    @Test func emptyTextHasNoEvents() {
        #expect(DriverLog.events(in: "").isEmpty)
    }
}
