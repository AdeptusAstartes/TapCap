//
//  AndroidSDK.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

public enum AndroidSDKError: Error, CustomStringConvertible {
    case notFound(String)

    /// The folder chosen in Settings isn't an Android SDK, or isn't one anymore.
    case chosenIsMissing(String)

    /// The SDK chosen in Settings doesn't have one of the tools.
    case notInChosen(tool: String, folder: String)

    /// What was picked in Settings isn't an Android SDK.
    case notAnSDK(String)

    public var description: String {
        switch self {
        case .notFound(let tool):
            return "Couldn't find \(tool) (looked on the PATH and in the Android SDK). It comes with Android Studio."

        case .chosenIsMissing(let folder):
            return "The Android SDK chosen in TapCap's Settings isn't there: \(folder). Choose another in Settings, under Tools, or go back to Automatic."

        case .notInChosen(let tool, let folder):
            return "The Android SDK chosen in TapCap's Settings has no \(tool): \(folder). Install it with Android Studio's SDK Manager, or choose another SDK in Settings, under Tools."

        case .notAnSDK(let folder):
            return "This doesn't seem to be an Android SDK: \(folder). It should have a platform-tools folder with adb in it."
        }
    }
}

/// The Android SDK's command-line tools.
public enum AndroidSDK {

    /// Whether this Mac can work with Android projects: it has the Android SDK, and a Java for Gradle to run on.
    /// Tests that need them skip themselves without them.
    public static func isInstalled() async -> Bool {
        guard (try? Self.folder()) != nil else {
            return false
        }

        return await Gradle.hasJava()
    }

    /// `adb`, which talks to emulators.
    static func adb() throws -> String {
        return try Self.tool(name: "adb", folder: "platform-tools")
    }

    /// The emulator's own version, such as "37.2.13".
    static func emulatorVersion() async throws -> String {
        let output = try await Shell.run(executable: try Self.tool(name: "emulator", folder: "emulator"), arguments: ["-version"])

        guard let version = output.firstMatch(of: /emulator version (\d+\.\d+\.\d+)/) else {
            return "unknown"
        }

        return String(version.1)
    }

    /// Runs a command in an emulator's shell.
    @discardableResult
    static func shell(serial: String, command: String) async throws -> String {
        return try await Shell.run(executable: try Self.adb(), arguments: ["-s", serial, "shell", command])
    }

    /// Moves a file from an emulator to the Mac.
    static func pull(serial: String, from remote: String, to url: URL) async throws {
        try await Shell.run(executable: try Self.adb(), arguments: ["-s", serial, "pull", remote, url.path])
        try await Self.shell(serial: serial, command: "rm -f \(remote)")
    }

    /// Asks the emulator itself something (not the Android inside it), and returns the first line of its answer.
    static func console(serial: String, command: [String]) async throws -> String {
        let output = try await Shell.run(executable: try Self.adb(), arguments: ["-s", serial, "emu"] + command)
        return output.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
    }

    /// Where the SDK is: where Settings says, or else where the environment does, or where Android Studio puts it. Nil
    /// if there isn't one.
    ///
    /// A chosen one that's gone is an error, as it is for Maestro.
    public static func folder(chosen: String? = TapCapState.load().androidSDKPath) throws -> String? {
        if let chosen {
            guard Self.isSDK(folder: chosen) else {
                throw AndroidSDKError.chosenIsMissing(chosen)
            }

            return chosen
        }

        let environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path

        return [environment["ANDROID_HOME"], environment["ANDROID_SDK_ROOT"], "\(home)/Library/Android/sdk"].compactMap { folder in
            return folder
        }.first { folder in
            return FileManager.default.fileExists(atPath: folder)
        }
    }

    public static func isSDK(folder: String) -> Bool {
        return FileManager.default.isExecutableFile(atPath: "\(folder)/platform-tools/adb")
    }

    /// A tool in the SDK, or, unless the SDK was chosen in Settings, on the PATH.
    static func tool(name: String, folder: String, chosen: String? = TapCapState.load().androidSDKPath) throws -> String {
        if let sdk = try Self.folder(chosen: chosen), FileManager.default.isExecutableFile(atPath: "\(sdk)/\(folder)/\(name)") {
            return "\(sdk)/\(folder)/\(name)"
        }

        if let chosen {
            throw AndroidSDKError.notInChosen(tool: name, folder: chosen)
        }

        guard let path = Shell.find(executable: name) else {
            throw AndroidSDKError.notFound(name)
        }

        return path
    }
}
