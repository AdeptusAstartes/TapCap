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

    /// With two pinches: two fingers each.
    @Test func xcuitest() async throws {
        var settings = TapCapSettings()
        settings.runner = .xcuitest
        settings.project = TestDevices.testBed.appendingPathComponent("ios/Gestures.xcodeproj").path
        settings.scheme = "Gestures"
        settings.test = "GesturesUITests/JourneyUITests/testJourney"
        try await self.check(settings: settings, counts: [.tap: 11, .swipe: 9, .longPress: 1])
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
