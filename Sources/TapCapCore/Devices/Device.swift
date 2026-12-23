//
//  Device.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// A device takes can be recorded on. Everything that differs between an iOS simulator and an Android
/// emulator is behind this, so a take (`TakeSession`) is the same on both.
public protocol Device: Sendable {

    /// What the device's own tools call it: a simulator's UDID, an emulator's adb serial number.
    var id: String { get }
    var name: String { get }

    /// The model, for a take's record: "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro".
    var deviceType: String { get }
    var platform: DevicePlatform { get }

    /// The screen's size and scale.
    func display() async throws -> DeviceDisplay

    /// The version of the tool the device comes from (Xcode, the Android emulator). What TapCap reads
    /// from a device can change with it.
    func toolVersion() async throws -> ToolVersion

    /// A recording of the screen, ready to start, which will be written to `url`.
    func makeRecording(to url: URL) -> any ScreenRecording

    /// Connects to the screen, to show it live. Throws if that isn't possible; the live view shows a
    /// screenshot instead.
    func makeLiveScreen() async throws -> any LiveScreen

    /// Saves a screenshot, at full resolution, as a PNG.
    func saveScreenshot(to url: URL) async throws

    /// Where the touches come from when `runner` makes them. Which log has them, and has them most
    /// exactly, depends on both.
    func makeTouchSource(for runner: RunnerKind) async throws -> any TouchSource

    /// A test driver already running on the device, if there is one that would make a take fail.
    func runningDriver() async -> MaestroDriver?

    /// When an app first replaced its launch screen with its own content after a moment, on the Mac's clock,
    /// whatever opened it. Nil if none did, or the device's log doesn't say.
    func appOpened(after start: Date) async -> Date?

    /// Overrides the status bar with the kind shown in screenshots and app previews: a fixed time, full battery
    /// and signal. Each platform picks its own time (9:41 on iOS, as in Apple's own). Returns false if it
    /// changed nothing: the device can't, or its status bar was overridden by hand already.
    func overrideStatusBar() async throws -> Bool

    /// Puts back what `overrideStatusBar` changed.
    func restoreStatusBar() async
}

extension Device {
    public func runningDriver() async -> MaestroDriver? {
        return nil
    }

    public func overrideStatusBar() async throws -> Bool {
        return false
    }

    public func restoreStatusBar() async {
    }
}

public enum DevicePlatform: String, CaseIterable, Codable, Sendable {
    case iOS
    case android

    /// What its devices are called: "iOS simulator".
    public var deviceKind: String {
        switch self {
        case .iOS:
            return "iOS simulator"

        case .android:
            return "Android emulator"
        }
    }

    /// Several platforms' devices: "iOS simulator or Android emulator".
    public static func deviceKinds(of platforms: [DevicePlatform]) -> String {
        return platforms.map { platform in
            return platform.deviceKind
        }.joined(separator: " or ")
    }
}
