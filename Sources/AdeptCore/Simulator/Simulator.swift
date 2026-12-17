//
//  Simulator.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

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

    /// The device's screen, from its device type's `capabilities.plist`: its size in pixels,
    /// portrait, and its scale. That file isn't a documented format, so an Adept file's `scale` can
    /// override the scale.
    public static func display(of device: SimulatorDevice) async throws -> DeviceDisplay {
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

        return DeviceDisplay(width: width, height: height, scale: scale)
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
