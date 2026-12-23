//
//  AndroidTouchTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import TapCapCore

/// The fixtures are from a 1280×2856 emulator (Pixel 10 Pro, Android 17) running the test bed's
/// app, whose own touch log gave the positions expected here.
struct AndroidTouchTests {
    let screen = CGSize(width: 1280, height: 2856)
    let bootedAt = Date(timeIntervalSince1970: 1_000_000)

    func fixture(name: String, type: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: type, subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    func lines(name: String) throws -> [String] {
        return String(decoding: try self.fixture(name: name, type: "log"), as: UTF8.self).split(separator: "\n").map(String.init)
    }

    func isNear(point: VideoPoint, x: Double, y: Double) -> Bool {
        return hypot(point.x - x, point.y - y) < 1
    }

    // MARK: - Perfetto

    // An instrumented test's tap, two-finger pinch (shortened), and tap in landscape.
    @Test func readsEveryFingerFromAPerfettoTrace() throws {
        let samples = PerfettoTrace.samples(trace: try self.fixture(name: "perfetto-sample", type: "pftrace"), bootedAt: self.bootedAt)
        let touches = FingerTracker.touches(samples: samples, recordingStart: self.bootedAt, duration: 100_000, scale: 3)

        #expect(touches.map(\.kind) == [.tap, .swipe, .swipe, .tap])
        #expect(touches[0].from == VideoPoint(x: 640, y: 1476))
        #expect(abs(touches[0].start - 59782.148) < 0.000_1)

        #expect(touches[1].from == VideoPoint(x: 549, y: 1701))
        #expect(touches[1].to == VideoPoint(x: 185, y: 2325))
        #expect(touches[2].from == VideoPoint(x: 731, y: 1389))
        #expect(touches[2].to == VideoPoint(x: 1095, y: 765))
    }

    @Test func perfettoPositionsStayUprightInLandscape() throws {
        let samples = PerfettoTrace.samples(trace: try self.fixture(name: "perfetto-sample", type: "pftrace"), bootedAt: self.bootedAt)

        // The app got this tap at (415, 1136) on the turned screen.
        let upright = ScreenRotation.left.upright(point: VideoPoint(x: 415, y: 1136), screen: self.screen)
        #expect(samples.last?.point == upright)
    }

    @Test func skipsPerfettosZeroedCopies() throws {
        let samples = PerfettoTrace.samples(trace: try self.fixture(name: "perfetto-sample", type: "pftrace"), bootedAt: self.bootedAt)

        #expect(!samples.contains { sample in
            return sample.point == VideoPoint(x: 0, y: 0)
        })
    }

    @Test func aPerfettoTraceCutShortKeepsWhatCameBefore() throws {
        let trace = try self.fixture(name: "perfetto-sample", type: "pftrace")
        let all = PerfettoTrace.samples(trace: trace, bootedAt: self.bootedAt)
        let cut = PerfettoTrace.samples(trace: trace.prefix(trace.count - 20), bootedAt: self.bootedAt)

        #expect(cut == Array(all.dropLast()))
    }

    // MARK: - getevent

    // Two clicks in one spot, a drag, a click and hold, and the start of a pinch.
    @Test func readsClicksFromGetEvent() throws {
        var log = GetEventLog(screen: self.screen, bootedAt: self.bootedAt)
        let samples = try self.lines(name: "getevent-sample").flatMap { line in
            return log.samples(line: line)
        }
        let touches = FingerTracker.touches(samples: samples, recordingStart: self.bootedAt, duration: 1_000_000, scale: 3)

        #expect(touches.prefix(4).map(\.kind) == [.tap, .tap, .swipe, .longPress])
        #expect(self.isNear(point: touches[0].from, x: 300, y: 700))

        // The second click sent no position, because it hadn't changed.
        #expect(touches[1].from == touches[0].from)

        #expect(self.isNear(point: touches[2].from, x: 600, y: 2000))
        #expect(self.isNear(point: touches[2].to, x: 600, y: 1640))
        #expect(abs(touches[3].move - 1.0186) < 0.001)

        #expect(touches.count == 6)
        #expect(self.isNear(point: touches[4].from, x: 613, y: 1320))
        #expect(self.isNear(point: touches[5].from, x: 661, y: 1536))
    }

    @Test func readsGetEventWithoutTheDevice() {
        var log = GetEventLog(screen: self.screen, bootedAt: self.bootedAt)
        let samples = [
            "[       1.500000] EV_ABS       ABS_MT_TRACKING_ID   00000000",
            "[       1.500000] EV_ABS       ABS_MT_POSITION_X    00007fff",
            "[       1.500000] EV_ABS       ABS_MT_POSITION_Y    00000000",
            "[       1.500000] EV_SYN       SYN_REPORT           00000000"
        ].flatMap { line in
            return log.samples(line: line)
        }

        #expect(samples == [FingerSample(time: self.bootedAt.addingTimeInterval(1.5), finger: 0, down: true, point: VideoPoint(x: 1280, y: 0))])
    }

    // MARK: - Maestro's log

    /// Every way Maestro 2.14.0 taps, swipes, and scrolls, then landscape right and upside down.
    @Test func readsEveryKindOfMaestroTouch() throws {
        let start = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12, minute: 23)))
        var log = MaestroAndroidLog(recordingStart: start, screen: self.screen)
        let touches = try self.lines(name: "maestro-android-sample").flatMap { line in
            return log.touches(line: line)
        }

        func tap(x: Double, y: Double) -> [VideoPoint] {
            return [VideoPoint(x: x, y: y), VideoPoint(x: x, y: y)]
        }

        func swipe(fromX: Double, fromY: Double, toX: Double, toY: Double) -> [VideoPoint] {
            return [VideoPoint(x: fromX, y: fromY), VideoPoint(x: toX, y: toY)]
        }

        let like = tap(x: 640, y: 1476)

        // What the app's own log says, turned upright.
        #expect(touches.map { touch in
            return [touch.from, touch.to]
        } == [
            like, like,
            like, like, like,
            tap(x: 640, y: 1485),
            like,
            tap(x: 378, y: 2712),
            swipe(fromX: 640, fromY: 1428, toX: 640, toY: 285),
            swipe(fromX: 640, fromY: 571, toX: 640, toY: 2570),
            swipe(fromX: 1152, fromY: 1428, toX: 128, toY: 1428),
            swipe(fromX: 128, fromY: 1428, toX: 1152, toY: 1428),
            swipe(fromX: 640, fromY: 1545, toX: 128, toY: 1545),
            swipe(fromX: 640, fromY: 1545, toX: 1152, toY: 1545),
            swipe(fromX: 640, fromY: 1999, toX: 652, toY: 942),
            swipe(fromX: 600, fromY: 2000, toX: 700, toY: 1500),
            swipe(fromX: 640, fromY: 1428, toX: 640, toY: 285),
            swipe(fromX: 640, fromY: 1428, toX: 640, toY: 285),
            swipe(fromX: 640, fromY: 1428, toX: 640, toY: 285),
            tap(x: 384, y: 1142),
            swipe(fromX: 640, fromY: 1428, toX: 128, toY: 1428),
            swipe(fromX: 896, fromY: 1714, toX: 422, toY: 1686),
            tap(x: 384, y: 2142),
            tap(x: 960, y: 2000)
        ])

        #expect(touches[0].kind == .tap)
        #expect(abs(touches[0].start - 6.729) < 0.000_1)
        #expect(abs(touches[4].start - touches[3].start - 0.5) < 0.000_1)
        #expect(touches[14].move == 0.7)
        #expect(touches[17].move == 0.601)
        #expect(touches[19].kind == .longPress && touches[19].move == 3)
    }

    @Test func maestroTimesCrossMidnight() throws {
        let start = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 23, minute: 59, second: 50)))
        var log = MaestroAndroidLog(recordingStart: start, screen: self.screen)
        let touches = log.touches(line: "00:00:05.250 [ INFO] maestro.Maestro.hierarchyBasedTap-ogj28Uc: Tapping at (640, 1476) using hierarchy based logic for wait")

        #expect(touches.count == 1)
        #expect(abs(touches[0].start - 15.25) < 0.000_1)
    }

    /// A command that ends with a warning logs its details a second time.
    @Test func aWarnedMaestroSwipeCountsOnce() {
        let start = Date()
        var log = MaestroAndroidLog(recordingStart: start, screen: self.screen)
        let details = "12:00:00.100 [ INFO] maestro.cli.runner.MaestroCommandRunner.runCommands$lambda$11: Swipe metadata CommandMetadata(evaluatedCommand=MaestroCommand(swipeCommand=SwipeCommand(direction=UP, startPoint=null, endPoint=null, elementSelector=null, startRelative=null, endRelative=null, duration=400)))"
        let touches = [
            "12:00:00.100 [ INFO] maestro.cli.runner.MaestroCommandRunner.runCommands$lambda$0: Swipe RUNNING",
            details,
            details
        ].flatMap { line in
            return log.touches(line: line)
        }

        #expect(touches.count == 1)
    }
}
