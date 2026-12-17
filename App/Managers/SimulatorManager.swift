//
//  SimulatorManager.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import AppKit
import CoreVideo
import Foundation
import ImageIO

enum ScreenshotError: Error, CustomStringConvertible {
    case unreadable

    var description: String {
        return "The simulator's screenshot couldn't be read."
    }
}

/// Talks to the iOS Simulator (through AdeptCore's `Simulator`) and the test runner. Not a
/// singleton: it keeps no state.
@MainActor
final class SimulatorManager {

    /// The apps that show simulators' windows: Xcode 27's Device Hub, and the Simulator app before it.
    private static let simulatorAppIDs = ["com.apple.dt.Devices", "com.apple.iphonesimulator"]

    /// Hides the apps showing simulators (as ⌘H would) and returns the ones that were showing, to
    /// show again with `show(apps:)`.
    func hideSimulatorApps() -> [NSRunningApplication] {
        let showing = Self.simulatorAppIDs.flatMap { identifier in
            return NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
        }.filter { app in
            return !app.isHidden
        }

        for app in showing {
            app.hide()
        }

        return showing
    }

    func show(apps: [NSRunningApplication]) {
        for app in apps {
            app.unhide()
        }
    }

    /// The simulators that are booted right now.
    func bootedDevices() async throws -> [SimulatorDevice] {
        return try await Simulator.bootedDevices()
    }

    /// Why a take would fail because of something already running on a simulator (a Maestro
    /// driver), or nil if nothing is.
    func leftoverProblem(runner: any TestRunner, device: SimulatorDevice) async -> String? {
        return await runner.leftoverProblem(device: device)
    }

    /// A live view of a simulator's screen.
    func liveScreen(udid: String) async throws -> SimulatorScreen {
        return try await SimulatorScreen(udid: udid)
    }

    /// A screenshot of a simulator's screen, at full resolution, as a BGRA frame.
    func screenshot(udid: String) async throws -> CVPixelBuffer {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("adept-screenshot-\(UUID().uuidString).png")

        defer {
            try? FileManager.default.removeItem(at: file)
        }

        try await Simulator.screenshot(udid: udid, to: file)

        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ScreenshotError.unreadable
        }

        return try FrameMaker.makeFrame(image: image)
    }
}
