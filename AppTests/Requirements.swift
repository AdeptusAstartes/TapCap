//
//  Requirements.swift
//  TapCap
//
//  Created on 12/21/26.
//

import TapCapCore
import Foundation
import Testing

extension Trait where Self == ConditionTrait {

    /// For tests that list Android tests.
    static var needsAndroidTools: Self {
        return .enabled(Comment(rawValue: Requirements.android)) {
            return await Requirements.hasAndroidTools()
        }
    }

    /// For tests that list UI tests.
    static var needsSimulator: Self {
        return .enabled(Comment(rawValue: Requirements.simulator)) {
            return await Requirements.hasSimulator()
        }
    }
}

/// What a test needs besides Xcode. Without it, the test skips itself and says why, so anyone can run the
/// rest: a contributor may have no Android tools, or no simulator running. CI has everything.
enum Requirements {
    static let android = "Needs the Android SDK and a Java: listing Android tests asks the project's Gradle."
    static let simulator = "Needs a booted iOS simulator: listing UI tests builds them for one."

    /// Whether this Mac has the Android SDK and a Java, looked for where the app would find them.
    static func hasAndroidTools() async -> Bool {
        Self.useRealAndroidTools()
        return await AndroidSDK.isInstalled()
    }

    static func hasSimulator() async -> Bool {
        let devices = (try? await DeviceManager().runningDevices()) ?? []

        return devices.contains { device in
            return device.platform == .iOS
        }
    }

    /// The app looks for the Android SDK and Gradle's downloads in its home folder, which for these tests
    /// is one of their own: they're pointed at the real ones, as the UI tests do.
    static func useRealAndroidTools() {
        guard let home = getpwuid(getuid()).map({ record in
            return String(cString: record.pointee.pw_dir)
        }) else {
            return
        }

        if ProcessInfo.processInfo.environment["ANDROID_HOME"] == nil {
            setenv("ANDROID_HOME", home + "/Library/Android/sdk", 1)
        }

        setenv("GRADLE_USER_HOME", home + "/.gradle", 1)

        // Gradle otherwise keeps a process running for hours, and the Dock shows TapCap as still running because of it.
        setenv("GRADLE_OPTS", "-Dorg.gradle.daemon=false", 1)
    }
}
