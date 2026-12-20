//
//  Emulator.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Finds Android emulators and answers questions about them, through `adb`.
public enum Emulator {

    /// The emulators running right now. Phones connected to the Mac are left out: they can't be
    /// recorded this way.
    public static func runningDevices() async throws -> [EmulatorDevice] {

        // Someone without the Android SDK has no emulators, which isn't an error.
        guard let adb = try? AndroidSDK.adb() else {
            return []
        }

        let output = try await Shell.run(executable: adb, arguments: ["devices"])
        var devices: [EmulatorDevice] = []

        for serial in Self.serials(list: output) {
            devices.append(try await Self.device(serial: serial))
        }

        return devices.sorted { first, second in
            return first.name < second.name
        }
    }

    /// The emulators that have finished starting in what `adb devices` prints: "emulator-5554	device".
    static func serials(list: String) -> [String] {
        return list.split(whereSeparator: \.isNewline).compactMap { line in
            let words = line.split(whereSeparator: \.isWhitespace)

            guard words.count == 2, words[0].hasPrefix("emulator-"), words[1] == "device" else {
                return nil
            }

            return String(words[0])
        }
    }

    /// The screen's size and scale, from `wm`. Android's scale is its density over 160. A density someone
    /// has changed (Display size in Settings) is listed last, and is the one in use.
    static func display(wm: String) -> DeviceDisplay? {
        guard let size = wm.firstMatch(of: /Physical size: (\d+)x(\d+)/),
              let density = wm.matches(of: /density: (\d+)/).last,
              let width = Double(size.1), let height = Double(size.2), let dots = Double(density.1) else {
            return nil
        }

        return DeviceDisplay(width: width, height: height, scale: dots / 160)
    }

    /// How the screen is turned right now.
    static func rotation(serial: String) async throws -> ScreenRotation {
        let output = try await AndroidSDK.shell(serial: serial, command: "dumpsys window displays | grep -m 1 mCurrentRotation")

        guard let degrees = output.firstMatch(of: /mCurrentRotation=ROTATION_(\d+)/), let value = Int(degrees.1) else {
            return .upright
        }

        return ScreenRotation(rawValue: value / 90) ?? .upright
    }

    /// Whether Perfetto can read touches here (see `PerfettoTrace`).
    static func hasInputTracing(serial: String) async -> Bool {
        let output = try? await AndroidSDK.shell(serial: serial, command: "perfetto --query")
        return output?.contains("android.input.inputevent") ?? false
    }

    private static func device(serial: String) async throws -> EmulatorDevice {
        let name = try await AndroidSDK.console(serial: serial, command: ["avd", "name"])
        let folder = try await AndroidSDK.console(serial: serial, command: ["avd", "path"])
        let settings = (try? String(contentsOfFile: "\(folder)/config.ini", encoding: .utf8)) ?? ""

        // "hw.device.name=pixel_10_pro" (some versions write spaces around the "=").
        let model = settings.firstMatch(of: /hw\.device\.name *= *(\S+)/).map { match in
            return String(match.1)
        }

        return EmulatorDevice(serial: serial, name: name, deviceType: model ?? "")
    }
}
