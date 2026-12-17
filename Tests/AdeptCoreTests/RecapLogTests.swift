//
//  RecapLogTests.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation
import Testing
@testable import AdeptCore

struct RecapLogTests {

    // Real `log stream --style ndjson` lines from a Maestro 2.14.0 take on an iPhone 18 Pro
    // simulator (Xcode 27.2, iOS 27.2): the stream's first line, a tap, a typed character and a
    // short sideways swipe.
    var sampleLines: [String] {
        get throws {
            let url = try #require(Bundle.module.url(forResource: "recap-sample", withExtension: "ndjson", subdirectory: "Fixtures"))
            return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map { line in
                return String(line)
            }
        }
    }

    // The iPhone 18 Pro's screen.
    let display = SimulatorDisplay(width: 1206, height: 2622, scale: 3)

    var sampleEvents: [RecapEvent] {
        get throws {
            return try self.sampleLines.compactMap { line in
                return RecapLog.event(line: line)
            }
        }
    }

    func samples(events: [RecapEvent]) -> [FingerSample] {
        return events.map { event in
            let point = VideoPoint(x: event.x * self.display.width, y: event.y * self.display.height)
            return FingerSample(time: event.time, finger: 0, down: event.touching, point: point)
        }
    }

    @Test func readsOnlyFingerEvents() throws {
        let events = try self.sampleEvents

        // The stream notice and the typed character aren't touches: 11 tap events, 16 swipe events.
        #expect(events.count == 27)
        #expect(events.filter { event in
            return !event.touching
        }.count == 2)
        #expect(events[0].x == 0.248756 && events[0].y == 0.029748)
    }

    @Test func readsTimesToTheMicrosecond() throws {
        let time = try #require(RecapLog.date(timestamp: "2026-12-16 19:36:29.370799-0500"))
        let expected = try #require(ISO8601DateFormatter().date(from: "2026-12-17T00:36:29Z")).addingTimeInterval(0.370799)
        #expect(abs(time.timeIntervalSince(expected)) < 0.000_001)
    }

    @Test func makesATapAndASwipeWithItsPath() throws {
        let events = try self.sampleEvents
        let start = events[0].time.addingTimeInterval(-1)
        let tracker = FingerTracker(recordingStart: start, scale: self.display.scale)

        for sample in self.samples(events: events) {
            tracker.add(sample: sample)
        }

        let touches = tracker.touches()
        #expect(touches.count == 2)

        let tap = touches[0]
        #expect(tap.kind == .tap)
        #expect(abs(tap.start - 1) < 0.001)
        #expect(abs(tap.from.x - 300) < 0.5 && abs(tap.from.y - 78) < 0.5)

        let swipe = touches[1]
        #expect(swipe.kind == .swipe)
        #expect(abs(swipe.from.x - 180) < 0.5 && abs(swipe.to.x - 1023) < 0.5)
        #expect(abs(swipe.move - 0.251) < 0.002)
        #expect(swipe.path?.count == 16)
        #expect(swipe.path?.first?.time == 0)
    }

    @Test func reportsATouchUnderOneIDAsItGrows() {
        let start = Date(timeIntervalSince1970: 1000)
        let tracker = FingerTracker(recordingStart: start, scale: 3)
        let here = VideoPoint(x: 600, y: 1200)
        var reported: [(id: Int, touch: Touch)] = []

        // Held still for a second: a tap at first, then a long press.
        for step in 0...10 {
            let sample = FingerSample(time: start.addingTimeInterval(Double(step) * 0.1), finger: 0, down: step < 10, point: here)

            if let update = tracker.add(sample: sample) {
                reported.append(update)
            }
        }

        #expect(reported.count == 11)
        #expect(Set(reported.map { update in
            return update.id
        }) == [0])
        #expect(reported[0].touch.kind == .tap)
        #expect(reported[10].touch.kind == .longPress)
        #expect(abs(reported[10].touch.move - 1) < 0.001)

        // The next touch gets a new ID; a lift with no finger down is ignored.
        #expect(tracker.add(sample: FingerSample(time: start.addingTimeInterval(2), finger: 0, down: true, point: here))?.id == 1)
        #expect(tracker.add(sample: FingerSample(time: start.addingTimeInterval(3), finger: 5, down: false, point: here)) == nil)
    }

    // Real XCTest gesture steps from an XCUITest run (Xcode 27.2, iOS 27.2): a one-finger tap,
    // then a two-finger pinch.
    var sampleActions: [XCTestAction] {
        get throws {
            let url = try #require(Bundle.module.url(forResource: "xctest-actions-sample", withExtension: "ndjson", subdirectory: "Fixtures"))
            return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").compactMap { line in
                return XCTestActionLog.action(line: String(line))
            }
        }
    }

    @Test func readsGestureSteps() throws {
        let actions = try self.sampleActions
        #expect(actions.count == 5)
        #expect(XCTestActionLog.gestures(actions: actions).count == 2)

        let pinchStart = actions[2]
        #expect(pinchStart.offset == 0)
        #expect(pinchStart.fingers.count == 2)
        #expect(pinchStart.fingers[2]?.x == 216.429931640625)
        #expect(actions[4].offset == 2.1 && actions[4].lifting == [1, 2])
    }

    @Test func makesThePinchsSecondFinger() throws {
        let actions = try self.sampleActions
        let samples = XCTestActionLog.extraFingerSamples(actions: actions, scale: 3)

        // Only the pinch has a second finger; the tap's one finger is the recap log's.
        #expect(Set(samples.map { sample in
            return sample.finger
        }) == [2])

        let first = try #require(samples.first)
        let last = try #require(samples.last)
        #expect(first.down && !last.down)
        #expect(abs(first.time.timeIntervalSince(actions[2].time) - 0.005) < 0.000_01)
        #expect(abs(last.time.timeIntervalSince(first.time) - 2.1) < 0.000_01)
        #expect(abs(first.point.x - 216.429931640625 * 3) < 0.001)
        #expect(abs(last.point.y - 466.39617919921875 * 3) < 0.001)

        let tracker = FingerTracker(recordingStart: first.time, scale: 3)

        for sample in samples {
            tracker.add(sample: sample)
        }

        let touch = try #require(tracker.touches().first)
        #expect(touch.kind == .swipe)
        #expect(abs(touch.move - 2.1) < 0.001)
    }
}
