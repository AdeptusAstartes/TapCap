//
//  EmulatorDevice.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

public enum EmulatorError: Error, CustomStringConvertible {
    case noDisplay(EmulatorDevice)
    case noUITests(EmulatorDevice)

    public var description: String {
        switch self {
        case .noDisplay(let device):
            return "Couldn't work out the screen size of \(device.name)."

        case .noUITests(let device):
            return "\(device.name) is an Android emulator, and XCUITest only runs on iOS simulators."
        }
    }
}

/// A running Android emulator.
public struct EmulatorDevice: Device, Equatable {

    /// The versions of the Android emulator TapCap has been tested with.
    static let testedVersions = ["37.2.13"]

    /// The adb serial number: "emulator-5554".
    public var serial: String

    /// The virtual device's name, as `emulator -avd` takes it: "Pixel_10_Pro".
    public var name: String

    /// For example "pixel_10_pro".
    public var deviceType: String

    public var id: String {
        return self.serial
    }

    public var platform: DevicePlatform {
        return .android
    }

    public init(serial: String, name: String, deviceType: String) {
        self.serial = serial
        self.name = name
        self.deviceType = deviceType
    }

    public func display() async throws -> DeviceDisplay {
        let output = try await AndroidSDK.shell(serial: self.serial, command: "wm size; wm density")

        guard let display = Emulator.display(wm: output) else {
            throw EmulatorError.noDisplay(self)
        }

        return display
    }

    public func toolVersion() async throws -> ToolVersion {
        return ToolVersion(title: "Android Emulator", version: try await AndroidSDK.emulatorVersion(), tested: Self.testedVersions)
    }

    public func makeRecording(to url: URL) -> any ScreenRecording {
        return EmulatorRecording(serial: self.serial, url: url)
    }

    public func makeLiveScreen() async throws -> any LiveScreen {
        return try await EmulatorLiveScreen(serial: self.serial)
    }

    /// Android saves the screenshot on the emulator, so it's brought over from there.
    public func saveScreenshot(to url: URL) async throws {
        let remote = "/data/local/tmp/tapcap-\(UUID().uuidString).png"
        try await AndroidSDK.shell(serial: self.serial, command: "screencap -p \(remote)")
        try await AndroidSDK.pull(serial: self.serial, from: remote, to: url)
    }

    /// Android's demo mode, which SystemUI has for screenshots: 12:00 (Android has no time of its own, like
    /// Apple's 9:41), a full battery that isn't charging, full Wi-Fi, and no notification icons. Cellular
    /// isn't shown: demo mode's cellular settings draw a wrong icon on the emulator ("3G", empty bars).
    ///
    /// Android can't say whether demo mode is already on (entering it this way sets nothing that can be
    /// read), so this always returns true.
    public func overrideStatusBar() async throws -> Bool {
        let demo = "am broadcast -a com.android.systemui.demo -e command"
        try await self.withDemoModeAllowed(commands: [
            "\(demo) enter",
            "\(demo) clock -e hhmm 1200",
            "\(demo) battery -e level 100 -e plugged false",
            "\(demo) network -e wifi show -e level 4 -e fully true",
            "\(demo) notifications -e visible false"
        ])
        return true
    }

    public func restoreStatusBar() async {
        try? await self.withDemoModeAllowed(commands: ["am broadcast -a com.android.systemui.demo -e command exit"])
    }

    /// Runs demo mode commands. SystemUI ignores them, even "exit", unless the developer setting that allows
    /// demo mode is on, so it's turned on for them and then put back as it was. Demo mode stays as the
    /// commands left it either way.
    private func withDemoModeAllowed(commands: [String]) async throws {
        let allowed = try await AndroidSDK.shell(serial: self.serial, command: "settings get global sysui_demo_allowed")
        let before = allowed.trimmingCharacters(in: .whitespacesAndNewlines) == "1" ? "1" : "0"
        let all = ["settings put global sysui_demo_allowed 1"] + commands + ["settings put global sysui_demo_allowed \(before)"]

        // Output goes nowhere: each broadcast prints a line about itself.
        try await AndroidSDK.shell(serial: self.serial, command: all.map { command in
            return command + " > /dev/null"
        }.joined(separator: "; "))
    }

    public func makeTouchSource(for runner: RunnerKind) async throws -> any TouchSource {
        let display = try await self.display()
        let screen = CGSize(width: display.width, height: display.height)

        switch runner {
        case .maestro:
            let trace = await Emulator.hasInputTracing(serial: self.serial) ? PerfettoTouchSource(serial: self.serial) : nil
            return MaestroAndroidTouchSource(serial: self.serial, screen: screen, trace: trace)

        case .manual:
            return GetEventTouchSource(serial: self.serial, screen: screen)

        case .instrumented:
            return PerfettoTouchSource(serial: self.serial, emptyProblem: InstrumentedTestRunner.noTouches)

        case .xcuitest:
            throw EmulatorError.noUITests(self)
        }
    }
}
