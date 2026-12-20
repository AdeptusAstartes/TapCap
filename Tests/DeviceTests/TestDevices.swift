//
//  TestDevices.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation
import Testing
@testable import TapCapCore

/// What these tests run on. They need a booted simulator and a running emulator, and take minutes, so a
/// plain `swift test` skips them: `Scripts/test-takes.sh` runs them.
enum TestDevices {
    static let areEnabled = ProcessInfo.processInfo.environment["TAPCAP_TEST_TAKES"] != nil

    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let testBed = Self.repository.appendingPathComponent("TestBed")

    /// Where the takes go, to look at when a test fails. The script empties it before each run.
    static let takesFolder = Self.repository.appendingPathComponent(".build/TakeTests")

    static func simulator() async throws -> SimulatorDevice {
        return try Self.pick(devices: try await Simulator.bootedDevices(), variable: "TAPCAP_TEST_SIMULATOR", kind: "simulator")
    }

    static func emulator() async throws -> EmulatorDevice {
        return try Self.pick(devices: try await Emulator.runningDevices(), variable: "TAPCAP_TEST_EMULATOR", kind: "emulator")
    }

    /// The device the environment names, or the only one running.
    private static func pick<Found: Device>(devices: [Found], variable: String, kind: String) throws -> Found {
        let wanted = ProcessInfo.processInfo.environment[variable] ?? ""

        let matches = devices.filter { device in
            return wanted.isEmpty || device.id == wanted
        }

        guard matches.count == 1, let device = matches.first else {
            let running = devices.map { device in
                return "\(device.name) (\(device.id))"
            }.joined(separator: ", ")
            throw TestDeviceError(description: "These tests need one \(kind). Running: \(running.isEmpty ? "none" : running). Name one with --\(kind).")
        }

        return device
    }
}

struct TestDeviceError: Error, CustomStringConvertible {
    var description: String
}

/// Builds the test bed's apps as they are now and installs them, once for all the tests.
enum TestApps {
    static let onSimulator = Task {
        let device = try await TestDevices.simulator()
        let products = TestDevices.repository.appendingPathComponent(".build/TestBed")

        try await Shell.run(executable: "/usr/bin/xcrun", arguments: [
            "xcodebuild", "build", "-quiet", "-project", TestDevices.testBed.appendingPathComponent("ios/Gestures.xcodeproj").path,
            "-scheme", "Gestures", "-destination", "id=\(device.id)", "-derivedDataPath", products.path
        ])
        try await Shell.run(executable: "/usr/bin/xcrun", arguments: [
            "simctl", "install", device.id, products.appendingPathComponent("Build/Products/Debug-iphonesimulator/Gestures.app").path
        ])
    }

    static let onEmulator = Task {
        let device = try await TestDevices.emulator()
        try await Gradle(project: TestDevices.testBed.appendingPathComponent("android")).run(arguments: [":app:installDebug"], device: device.id)
    }
}
