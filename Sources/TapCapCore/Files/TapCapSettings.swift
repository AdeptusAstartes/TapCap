//
//  TapCapSettings.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Everything in a project file (`<name>.tapcap`). Files are always written in full, so every
/// setting is visible; a file missing settings still loads, with defaults for what's missing.
public struct TapCapSettings: Equatable, Codable, Sendable {

    /// The file format's version.
    public var tapcap: Int = TapCapFile.formatVersion

    /// The project these settings are for: the folder, Xcode project, or flow that was opened. The settings
    /// from `runner` to `variant` are then the kind of test chosen for it, and the test picked last. Empty
    /// in a file for only one test.
    public var workspace: String = ""

    /// What runs the take: "maestro" (a flow), "xcuitest" (a UI test), "instrumented" (an
    /// Android test), or "manual" (touches made by hand).
    public var runner: RunnerKind = .maestro

    /// For Maestro: the flow to run. Paths in this file are relative to it, or full paths.
    public var flow: String = ""

    /// For XCUITest, the Xcode project or workspace; for an Android test, the Gradle project's folder (the
    /// one with gradlew).
    public var project: String = ""

    /// For XCUITest: the scheme that builds the tests.
    public var scheme: String = ""

    /// For XCUITest: what to run, as xcodebuild's -only-testing takes it: a test
    /// ("AppUITests/PreviewTests/testPreview"), a class, or a whole test target.
    /// For an Android test, the test ("com.example.app.JourneyTest#journey") or its class.
    public var test: String = ""

    /// For an Android test: the Gradle module it's in, as Gradle writes it (":app").
    public var module: String = ""

    /// For an Android test: the build variant to test ("debug").
    public var variant: String = ""

    /// Where takes go (in a project, in a folder for each test). "~" is the home folder; a relative path is relative to the TapCap file.
    public var takesFolder: String = ""

    /// Video pixels per screen point. 0 works it out from the simulator.
    public var scale: Double = 0

    /// Whether the device's status bar is overridden during takes (and while the app has the project open):
    /// a fixed time, full battery, and signal, as in screenshots and app previews. The real one comes back after.
    public var overrideStatusBar: Bool = false

    /// Whether a take's video starts once the app is open, leaving out the home screen and the app launching. Only
    /// for an app the test opens before it touches anything.
    public var startWhenAppIsOpen: Bool = true

    /// The videos each take makes besides its own, at sizes made for where they're going (see `VideoOutput`).
    public var outputs: [VideoOutput] = []

    /// The color around the screen in an output whose shape it doesn't fill: "#RRGGBB".
    public var letterboxColor: String = "#000000"

    /// Whether the combined video has a click on each beat, for a Maestro flow that says it has one (see `Beat`).
    public var clickTrack: Bool = false

    public var style = TouchStyle()

    public init() {
    }
}

/// The kinds of runner a TapCap file can name.
public enum RunnerKind: String, Codable, Sendable {
    case maestro
    case xcuitest

    /// Android's own name for tests that run on a device (UI Automator, Espresso).
    case instrumented
    case manual

    /// The platforms it can record on.
    public var platforms: [DevicePlatform] {
        switch self {
        case .maestro, .manual:
            return DevicePlatform.allCases

        case .xcuitest:
            return [.iOS]

        case .instrumented:
            return [.android]
        }
    }
}
