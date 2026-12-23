//
//  DriverLogTests.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation
import Testing
@testable import TapCapCore

struct DriverLogTests {

    // Real lines from a Maestro 2.14.0 run: a swipe, a tap, typing, and an erase, with the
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

    // Real lines from Maestro 2.14.0 on an iPhone 18 Pro Max (440 × 956 points), turned each way.
    // The app being tested logged where each swipe landed: (248, 624), then (192, 332) to (44, 332).
    @Test func landscapeTouchesLandWhereTheAppSawThem() throws {
        let url = try #require(Bundle.module.url(forResource: "driver-landscape-sample", withExtension: "log", subdirectory: "Fixtures"))
        let events = try DriverLog.events(at: url)
        let scale = 3.0
        let touches = Touch.touches(from: events, recordingStart: try #require(events.first).time, duration: .greatestFiniteMagnitude,
                                    scale: scale, screen: CGSize(width: 440 * scale, height: 956 * scale))

        func pixel(x: Double, y: Double) -> VideoPoint {
            return VideoPoint(x: x * scale, y: y * scale)
        }

        #expect(touches.map(\.kind) == [.longPress, .tap, .swipe, .tap, .swipe])
        #expect(touches[0].from == pixel(x: 220, y: 504))
        #expect(touches[0].move == 3)

        // Taps are logged in portrait points even in landscape.
        #expect(touches[1].from == pixel(x: 271, y: 624))
        #expect(touches[3].from == pixel(x: 23, y: 846))

        // Turned left, then right.
        #expect(touches[2].from == pixel(x: 248, y: 624))
        #expect(touches[2].to == pixel(x: 396, y: 624))
        #expect(touches[4].from == pixel(x: 192, y: 332))
        #expect(touches[4].to == pixel(x: 44, y: 332))
    }

    // The simulator is usually turned before recording starts.
    @Test func orientationFromBeforeTheRecordingCounts() throws {
        let events = DriverLog.events(in: """
            2026-12-16 20:31:21.694830-0500 maestro-driver-iosUITests-Runner[50946:7984174] Device orientation is 3
            2026-12-16 20:31:21.842416-0500 maestro-driver-iosUITests-Runner[50946:7984174] [SwipeRouteHandlerV2] Swipe (v2) from (624.0, 192.0) to (624.0, 44.0) with 0.4 duration
            """)
        let swipe = try #require(events.last)
        let touches = Touch.touches(from: events, recordingStart: swipe.time, duration: 10, scale: 1, screen: CGSize(width: 440, height: 956))

        #expect(touches.map(\.from) == [VideoPoint(x: 248, y: 624)])
    }
}
