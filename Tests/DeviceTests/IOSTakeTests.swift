//
//  IOSTakeTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import TapCapCore

/// Real takes on an iOS simulator, one for each way of making touches.
@Suite(.serialized, .enabled(if: TestDevices.areEnabled))
struct IOSTakeTests {

    /// A flow that fails: the take is kept, marked failed, with the touches made before it failed.
    @Test func failingFlow() async throws {
        var settings = TapCapSettings()
        settings.runner = .maestro
        settings.flow = TestDevices.testBed.appendingPathComponent("maestro/failing/likes-three.yaml").path
        try await self.check(settings: settings, counts: [.tap: 2], passed: false)
    }

    /// A UI test that fails: the same, through XCUITest's own report.
    @Test func failingXCUITest() async throws {
        var settings = TapCapSettings()
        settings.runner = .xcuitest
        settings.project = TestDevices.testBed.appendingPathComponent("ios/Gestures.xcodeproj").path
        settings.scheme = "Like Fails"
        settings.test = "GesturesUITests/FailingUITests/testLikesThree"
        try await self.check(settings: settings, counts: [.tap: 2], passed: false)
    }

    @Test func maestro() async throws {
        var settings = TapCapSettings()
        settings.runner = .maestro
        settings.flow = TestDevices.testBed.appendingPathComponent("maestro/journey.yaml").path
        try await self.check(settings: settings, counts: [.tap: 11, .swipe: 5, .longPress: 1])
    }

    /// The flow's script moves the finger itself, through the part of Maestro TapCap starts for it. Each of its three
    /// drags has to stop exactly 200 points on, and TapCap has to draw them, a tap, a swipe, and a pinch's two fingers. Maestro doesn't document how it's asked, so
    /// this is what says a new version changed it.
    @Test func scriptedTouches() async throws {
        let device = try await TestDevices.simulator()
        let screen = try await device.display()
        try #require(screen.width / screen.scale == 440 && screen.height / screen.scale == 956, "The flow is for an iPhone 18 Pro Max")
        try await TestApps.onSimulator.value

        var settings = TapCapSettings()
        settings.runner = .maestro
        settings.flow = TestDevices.testBed.appendingPathComponent("maestro/scripted/scripted-touches.yaml").path
        let scroll = try await AppScrollLog.start(udid: device.id)
        try await self.check(settings: settings, counts: [.tap: 2, .swipe: 6])
        let offset = try #require(await scroll.finish())
        #expect(abs(offset - 600) < 0.5, "The list stopped at \(offset)")
    }

    /// With two pinches: two fingers each.
    @Test func xcuitest() async throws {
        var settings = TapCapSettings()
        settings.runner = .xcuitest
        settings.project = TestDevices.testBed.appendingPathComponent("ios/Gestures.xcodeproj").path
        settings.scheme = "Gestures"
        settings.test = "GesturesUITests/JourneyUITests/testJourney"
        try await self.check(settings: settings, counts: [.tap: 11, .swipe: 9, .longPress: 1])
    }

    /// A preview reports the touches a take would, as they happen, and leaves no files.
    @Test func preview() async throws {
        try await TestApps.onSimulator.value
        let folder = TestDevices.takesFolder.appendingPathComponent(UUID().uuidString)
        var settings = TapCapSettings()
        settings.runner = .maestro
        settings.flow = TestDevices.testBed.appendingPathComponent("maestro/scroll.yaml").path
        settings.takesFolder = folder.path
        let file = TapCapFile(url: folder.appendingPathComponent("test.tapcap.json"), settings: settings)
        let session = TakeSession(file: file, device: try await TestDevices.simulator())
        let (touches, reported) = AsyncStream<(Int, Touch)>.makeStream()

        let passed = try await session.preview { event in
            if case .touch(let touch, let id) = event {
                reported.yield((id, touch))
            }

            if case .warning(let text) = event {
                Issue.record("The preview warned: \(text)")
            }
        }

        reported.finish()
        var found: [Int: Touch.Kind] = [:]

        for await (id, touch) in touches {
            found[id] = touch.kind
        }

        #expect(passed == true)
        #expect(Dictionary(grouping: found.values, by: { kind in
            return kind
        }).mapValues(\.count) == [.tap: 1, .swipe: 2])
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    /// Paused at its first touch, a preview makes no more until it's resumed, and then finishes.
    @Test func pausedPreview() async throws {
        try await TestApps.onSimulator.value
        let folder = TestDevices.takesFolder.appendingPathComponent(UUID().uuidString)
        var settings = TapCapSettings()
        settings.runner = .maestro
        settings.flow = TestDevices.testBed.appendingPathComponent("maestro/scroll.yaml").path
        let file = TapCapFile(url: folder.appendingPathComponent("test.tapcap.json"), settings: settings)
        let session = TakeSession(file: file, device: try await TestDevices.simulator())
        let (touches, reported) = AsyncStream<Int>.makeStream()

        async let preview = session.preview { event in
            if case .touch(_, let id) = event {
                reported.yield(id)
            }
        }

        var iterator = touches.makeAsyncIterator()
        #expect(await iterator.next() == 0)
        session.pause()

        let resumed = Task {
            try await Task.sleep(for: .seconds(8))
            session.resume()
            return Date()
        }

        while await iterator.next() == 0 {
        }

        #expect(Date() > (try await resumed.value))
        #expect(try await preview == true)
        reported.finish()
    }

    /// Nothing can click in the simulator by itself, so Maestro makes the touches. A take by hand reads
    /// every touch iOS handles, whoever made it, and doesn't know about Maestro.
    @Test func byHand() async throws {
        let device = try await TestDevices.simulator()
        var settings = TapCapSettings()
        settings.runner = .manual

        try await self.check(settings: settings, counts: [.tap: 1, .swipe: 2]) {
            let run = try Maestro.test(flow: TestDevices.testBed.appendingPathComponent("maestro/scroll.yaml"), udid: device.id)

            try run.start { line in
            }

            #expect(await run.wait())

            if let driver = await device.runningDriver() {
                await Maestro.stop(driver: driver)
            }
        }
    }

    private func check(settings: TapCapSettings, counts: [Touch.Kind: Int], passed: Bool = true,
                       during: (@Sendable () async throws -> Void)? = nil) async throws {
        try await TestApps.onSimulator.value
        let device = try await TestDevices.simulator()
        let log = try await AppTouchLog.start(simulator: device)
        let (take, expected) = try await TakeCheck.record(settings: settings, device: device, log: log, during: during)

        #expect(take.record.passed == (during == nil ? passed : nil))
        TakeCheck.check(take: take, expected: expected, counts: counts)
        try await TakeCheck.checkDrawing(take: take, display: try await device.display())

        // A take by hand starts wherever the person started it.
        if during == nil {
            try await TakeCheck.checkStart(take: take)
        }
    }
}
