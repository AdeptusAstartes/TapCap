//
//  BackBoardLogTests.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation
import Testing
@testable import TapCapCore

struct BackBoardLogTests {

    // Real backboardd lines from an XCUITest run on an iPhone 18 Pro Max simulator (Xcode 27.2,
    // iOS 27.2): a tap (with one window's line among the screen's) and a two-finger pinch.
    var sampleSamples: [FingerSample] {
        get throws {
            let url = try #require(Bundle.module.url(forResource: "backboard-sample", withExtension: "ndjson", subdirectory: "Fixtures"))
            return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").flatMap { line in
                return BackBoardLog.samples(line: String(line))
            }
        }
    }

    @Test func readsOnlyTheScreensLines() throws {
        let samples = try self.sampleSamples

        // The window's line (in points) is skipped: no sample at (220, 504).
        #expect(!samples.contains { sample in
            return sample.point == VideoPoint(x: 220, y: 504)
        })
        #expect(samples.first?.point == VideoPoint(x: 660, y: 1512))
        #expect(Set(samples.map { sample in
            return sample.finger
        }) == [2, 3])
    }

    @Test func makesATapAndBothFingersOfAPinch() throws {
        let samples = try self.sampleSamples
        let start = try #require(samples.first).time
        let touches = FingerTracker.touches(samples: samples, recordingStart: start, duration: 100, scale: 3)

        #expect(touches.count == 3)
        #expect(touches[0].kind == .tap)
        #expect(touches[1].kind == .swipe && touches[2].kind == .swipe)

        let ends = Set(touches.dropFirst().map { touch in
            return touch.to
        })
        #expect(ends == [VideoPoint(x: 689, y: 1625), VideoPoint(x: 631, y: 1538)])
    }

    @Test func readsMouseTouchesAndOlderWording() {
        let time = Date(timeIntervalSince1970: 0)

        // The forms reported for a mouse click on iOS 27.2 and on iOS 26.5.
        let mouse = BackBoardLog.samples(message: "Digitizer token: 0x1; down; subevents: [ :: VendorDefined page:FF00 usage:102, path: 2; {438, 154}; down; touchID: 0x8; {438, 154}]", time: time)
        let older = BackBoardLog.samples(message: "Digitizer token: 0x1; up; subevents: [path: 2; {603, 870}; up; touchID: 0x8; {603, 870}]", time: time)

        #expect(mouse == [FingerSample(time: time, finger: 2, down: true, point: VideoPoint(x: 438, y: 154))])
        #expect(older == [FingerSample(time: time, finger: 2, down: false, point: VideoPoint(x: 603, y: 870))])
    }
}
