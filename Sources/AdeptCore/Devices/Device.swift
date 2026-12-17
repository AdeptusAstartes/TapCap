//
//  Device.swift
//  Adept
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

    /// The version of the tool the device comes from (Xcode, the Android emulator). What Adept reads
    /// from a device can change with it.
    func toolVersion() async throws -> ToolVersion

    /// A recording of the screen, ready to start, which will be written to `url`.
    func makeRecording(to url: URL) -> any ScreenRecording

    /// Where the touches come from when `runner` makes them. Which log has them, and has them most
    /// exactly, depends on both.
    func makeTouchSource(for runner: RunnerKind) async throws -> any TouchSource

    /// A test driver already running on the device, if there is one that would make a take fail.
    func runningDriver() async -> MaestroDriver?
}

extension Device {
    public func runningDriver() async -> MaestroDriver? {
        return nil
    }
}

public enum DevicePlatform: String, Codable, Sendable {
    case iOS
    case android
}
