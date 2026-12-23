//
//  AndroidTakeTests.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import TapCapCore

/// Real takes on an Android emulator, one for each way of making touches.
@Suite(.serialized, .enabled(if: TestDevices.areEnabled))
struct AndroidTakeTests {

    /// A flow that fails: the take is kept, marked failed, with the touches made before it failed.
    @Test func failingFlow() async throws {
        var settings = TapCapSettings()
        settings.runner = .maestro
        settings.flow = TestDevices.testBed.appendingPathComponent("maestro/failing/likes-three.yaml").path
        try await self.check(settings: settings, counts: [.tap: 2], passed: false)
    }

    /// An Android test that fails. Android's test tool reports success either way, so TapCap reads its
    /// output to tell.
    @Test func failingAndroidTest() async throws {
        try await self.check(settings: self.settings(test: "com.example.gestures.FailingTest#likesThree"), counts: [.tap: 2], passed: false)
    }

    @Test func maestro() async throws {
        var settings = TapCapSettings()
        settings.runner = .maestro
        settings.flow = TestDevices.testBed.appendingPathComponent("maestro/journey.yaml").path
        try await self.check(settings: settings, counts: [.tap: 11, .swipe: 5, .longPress: 1])
    }

    /// UI Automator, with two pinches: two fingers each.
    @Test func uiAutomator() async throws {
        try await self.check(settings: self.settings(test: "com.example.gestures.JourneyTest#journey"), counts: [.tap: 11, .swipe: 9, .longPress: 1])
    }

    @Test func espresso() async throws {
        try await self.check(settings: self.settings(test: "com.example.gestures.EspressoTest"), counts: [.tap: 1, .swipe: 1, .longPress: 1])
    }

    /// Clicks sent through the emulator's console, which arrive as a person's do.
    @Test func byHand() async throws {
        try await TestApps.onEmulator.value
        let device = try await TestDevices.emulator()
        try await AndroidSDK.shell(serial: device.id, command: "am start -W -S -n com.example.gestures/.MainActivity")

        var settings = TapCapSettings()
        settings.runner = .manual

        try await self.check(settings: settings, counts: [.tap: 2, .swipe: 1, .longPress: 1]) {
            func mouse(x: Int, y: Int, down: Bool) async throws {
                _ = try await AndroidSDK.console(serial: device.id, command: ["event", "mouse", "\(x)", "\(y)", "0", down ? "1" : "0"])
            }

            try await Task.sleep(for: .seconds(1))

            // The second click is in the same spot, which the emulator reports without a position.
            for _ in 0..<2 {
                try await mouse(x: 640, y: 1476, down: true)
                try await mouse(x: 640, y: 1476, down: false)
                try await Task.sleep(for: .milliseconds(500))
            }

            for y in stride(from: 2000, through: 1600, by: -50) {
                try await mouse(x: 600, y: y, down: true)
            }

            try await mouse(x: 600, y: 1600, down: false)
            try await Task.sleep(for: .milliseconds(500))
            try await mouse(x: 900, y: 1200, down: true)
            try await Task.sleep(for: .seconds(1))
            try await mouse(x: 900, y: 1200, down: false)
            try await Task.sleep(for: .milliseconds(500))
        }
    }

    private func settings(test: String) -> TapCapSettings {
        var settings = TapCapSettings()
        settings.runner = .instrumented
        settings.project = TestDevices.testBed.appendingPathComponent("android").path
        settings.module = ":app"
        settings.variant = "debug"
        settings.test = test
        return settings
    }

    private func check(settings: TapCapSettings, counts: [Touch.Kind: Int], passed: Bool = true,
                       during: (@Sendable () async throws -> Void)? = nil) async throws {
        try await TestApps.onEmulator.value
        let device = try await TestDevices.emulator()
        let log = try await AppTouchLog.start(emulator: device)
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
