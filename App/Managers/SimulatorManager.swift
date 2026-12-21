//
//  SimulatorManager.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import AppKit
import CoreVideo
import Foundation
import ImageIO

enum ScreenshotError: Error, CustomStringConvertible {
    case unreadable

    var description: String {
        return String(localized: .errorScreenshot)
    }
}

/// What the app does with a device beyond recording it: checking it before a take, taking a screenshot,
/// and hiding the apps that show simulators. Not a singleton: it keeps no state.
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

    /// Why a take would fail because of something already running on a simulator (a Maestro
    /// driver), or nil if nothing is.
    func leftoverProblem(runner: any TestRunner, device: any Device) async -> String? {
        return await runner.leftoverProblem(device: device)
    }

    /// A screenshot of a device's screen, at full resolution, as a BGRA frame.
    func screenshot(of device: any Device) async throws -> CVPixelBuffer {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("tapcap-screenshot-\(UUID().uuidString).png")

        defer {
            try? FileManager.default.removeItem(at: file)
        }

        try await device.saveScreenshot(to: file)

        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ScreenshotError.unreadable
        }

        return try FrameMaker.makeFrame(image: image)
    }
}
