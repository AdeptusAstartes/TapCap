//
//  SimulatorDevice.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// A booted iOS Simulator.
public struct SimulatorDevice: Device, Equatable {
    public var udid: String
    public var name: String

    /// For example "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro".
    public var deviceType: String

    public var id: String {
        return self.udid
    }

    public var platform: DevicePlatform {
        return .iOS
    }

    public init(udid: String, name: String, deviceType: String) {
        self.udid = udid
        self.name = name
        self.deviceType = deviceType
    }

    public func display() async throws -> DeviceDisplay {
        return try await Simulator.display(of: self)
    }

    public func toolVersion() async throws -> ToolVersion {
        return ToolVersion(title: "Xcode", version: await TapCapVersion.xcode(), tested: TapCapVersion.testedXcodeVersions)
    }

    public func makeRecording(to url: URL) -> any ScreenRecording {
        return SimulatorRecording(udid: self.udid, url: url)
    }

    public func makeLiveScreen() async throws -> any LiveScreen {
        return try await SimulatorScreen(udid: self.udid)
    }

    public func saveScreenshot(to url: URL) async throws {
        try await Simulator.screenshot(udid: self.udid, to: url)
    }

    public func overrideStatusBar() async throws -> Bool {
        return try await Simulator.overrideStatusBar(udid: self.udid)
    }

    public func restoreStatusBar() async {
        await Simulator.restoreStatusBar(udid: self.udid)
    }

    public func makeTouchSource(for runner: RunnerKind) async throws -> any TouchSource {
        switch runner {
        case .maestro:
            return await self.makeMaestroTouchSource()

        case .xcuitest:
            return RecapTouchSource(udid: self.udid, display: try await self.display())

        case .instrumented:
            throw TakeSessionError.wrongDevice(name: self.name, platform: self.platform, needed: [.android])

        case .manual:
            return BackBoardTouchSource(udid: self.udid)
        }
    }

    /// Maestro's driver and UI tests are both XCTest runners, and only one can run on a simulator.
    public func runningDriver() async -> MaestroDriver? {
        return try? await Maestro.driver(udid: self.udid)
    }

    /// The simulator's touch log (every touch with its real path), with Maestro's driver log as
    /// the backup when that can't be read.
    private func makeMaestroTouchSource() async -> any TouchSource {
        let display = try? await self.display()
        let driverLog = MaestroLogSource(udid: self.udid, display: display)

        guard let display else {
            return driverLog
        }

        return FallbackTouchSource(main: RecapTouchSource(udid: self.udid, display: display), mainName: "the simulator's touch log",
                                   backup: driverLog, backupName: "Maestro's driver log")
    }
}
