//
//  Simulator.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// A booted iOS Simulator.
public struct SimulatorDevice: Equatable, Hashable, Codable, Sendable, Identifiable {
    public var udid: String
    public var name: String

    /// For example "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro".
    public var deviceType: String

    public var id: String {
        return self.udid
    }

    public init(udid: String, name: String, deviceType: String) {
        self.udid = udid
        self.name = name
        self.deviceType = deviceType
    }
}

public enum SimulatorError: Error, CustomStringConvertible {
    case noScale(SimulatorDevice)
    case recordingDidNotStart(String)

    public var description: String {
        switch self {
        case .noScale(let device):
            return "Couldn't work out the screen scale of \(device.name) (\(device.deviceType)). Set \"scale\" in the Adept file."

        case .recordingDidNotStart(let output):
            return "The simulator didn't start recording: \(output)"
        }
    }
}

/// Talks to the iOS Simulator through `xcrun simctl`.
public enum Simulator {

    /// The simulators that are booted right now.
    public static func bootedDevices() async throws -> [SimulatorDevice] {
        let output = try await Shell.run(executable: "/usr/bin/xcrun", arguments: ["simctl", "list", "devices", "booted", "-j"])
        let list = try JSONDecoder().decode(DeviceList.self, from: Data(output.utf8))
        var devices: [SimulatorDevice] = []

        for runtimeDevices in list.devices.values {
            for device in runtimeDevices {
                devices.append(SimulatorDevice(udid: device.udid, name: device.name, deviceType: device.deviceTypeIdentifier ?? ""))
            }
        }

        return devices.sorted { first, second in
            return first.name < second.name
        }
    }

    /// Video pixels per screen point, from the device type's `capabilities.plist`. That file isn't
    /// a documented format, so an Adept file's `scale` can override this.
    public static func scale(of device: SimulatorDevice) async throws -> Double {
        return try await self.display(of: device).scale
    }

    /// The device's screen, from its device type's `capabilities.plist`: its size in pixels,
    /// portrait, and its scale.
    public static func display(of device: SimulatorDevice) async throws -> SimulatorDisplay {
        let output = try await Shell.run(executable: "/usr/bin/xcrun", arguments: ["simctl", "list", "devicetypes", "-j"])
        let list = try JSONDecoder().decode(DeviceTypeList.self, from: Data(output.utf8))

        guard let type = list.devicetypes.first(where: { type in
            return type.identifier == device.deviceType
        }) else {
            throw SimulatorError.noScale(device)
        }

        let plist = URL(fileURLWithPath: type.bundlePath).appendingPathComponent("Contents/Resources/capabilities.plist")

        guard let data = try? Data(contentsOf: plist),
              let capabilities = try? PropertyListDecoder().decode(Capabilities.self, from: data),
              let display = capabilities.capabilities.displays?.first(where: { display in
                  return display.screenID == 1
              }),
              let scale = display.scale,
              let width = display.width,
              let height = display.height else {
            throw SimulatorError.noScale(device)
        }

        return SimulatorDisplay(width: width, height: height, scale: scale)
    }

    /// Saves a screenshot of the simulator's screen as a PNG.
    public static func screenshot(udid: String, to url: URL) async throws {
        try await Shell.run(executable: "/usr/bin/xcrun", arguments: ["simctl", "io", udid, "screenshot", url.path])
    }

    private struct DeviceList: Decodable {
        let devices: [String: [Device]]
    }

    private struct Device: Decodable {
        let udid: String
        let name: String
        let deviceTypeIdentifier: String?
    }

    private struct DeviceTypeList: Decodable {
        let devicetypes: [DeviceType]
    }

    private struct DeviceType: Decodable {
        let identifier: String
        let bundlePath: String
    }

    private struct Capabilities: Decodable {
        let capabilities: Content
    }

    private struct Content: Decodable {
        let displays: [Display]?
    }

    private struct Display: Decodable {
        let screenID: Int?
        let scale: Double?
        let width: Double?
        let height: Double?
    }
}

/// A simulator's screen: its size in pixels (portrait) and its pixels per point.
public struct SimulatorDisplay: Equatable, Sendable {
    public var width: Double
    public var height: Double
    public var scale: Double

    public init(width: Double, height: Double, scale: Double) {
        self.width = width
        self.height = height
        self.scale = scale
    }
}

/// A screen recording of a simulator, made with `simctl io recordVideo`.
public final class ScreenRecording: @unchecked Sendable {
    public let url: URL
    private let process: StreamingProcess
    private let lock = NSLock()
    private var startTime: Date?
    private var output: [String] = []
    private var interrupted = false

    public init(udid: String, url: URL) {
        self.url = url
        self.process = StreamingProcess(executable: "/usr/bin/xcrun", arguments: ["simctl", "io", udid, "recordVideo", "--codec", "h264", "--force", url.path])
    }

    /// Starts recording and returns the wall-clock moment recording began: the sync point between
    /// the video and the driver log.
    public func start() async throws -> Date {
        try self.process.start { [weak self] line in
            self?.received(line: line)
        }

        // simctl says "Recording started" once frames are being captured.
        for _ in 0..<200 {
            if let startTime = self.recordedStart() {
                return startTime
            }

            if !self.process.isRunning {
                break
            }

            try await Task.sleep(for: .milliseconds(25))
        }

        self.process.interrupt()
        throw SimulatorError.recordingDidNotStart(self.recordedOutput())
    }

    /// Asks simctl to stop recording, without waiting for it to finish the file. Safe to call
    /// more than once: SIGINT is sent only the first time (a second one while simctl is
    /// finishing the file could leave it unplayable).
    public func interrupt() {
        self.lock.lock()
        let first = !self.interrupted
        self.interrupted = true
        self.lock.unlock()

        if first {
            self.process.interrupt()
        }
    }

    /// Stops recording with SIGINT, the only signal that makes simctl finish the file properly,
    /// and waits for the file to be finished.
    public func stop() async {
        self.interrupt()
        _ = await self.process.wait()
    }

    private func received(line: String) {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        self.output.append(line)

        if self.startTime == nil && line.contains("Recording started") {
            self.startTime = Date()
        }
    }

    private func recordedStart() -> Date? {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.startTime
    }

    private func recordedOutput() -> String {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.output.joined(separator: "\n")
    }
}
