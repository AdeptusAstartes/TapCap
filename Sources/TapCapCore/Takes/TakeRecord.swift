//
//  TakeRecord.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// TapCap's record of a take, saved as the hidden `.take.json` in the take's folder.
public struct TakeRecord: Equatable, Codable, Sendable {

    /// The record's format version (1 if missing). Raise it, and upgrade older records in
    /// `Take.load`, whenever the record itself is renamed or restructured.
    public var format: Int = Take.formatVersion

    public var tapCapFile: String

    /// What ran the take; nil in takes from before XCUITest, which were all Maestro.
    public var runner: RunnerKind?

    /// The Maestro flow's path, or for a UI test, the project's path.
    public var flow: String

    /// For a UI test: the test, class, or target run.
    public var test: String?

    public var device: TakeDevice

    /// Video pixels per screen point.
    public var scale: Double

    /// The wall-clock moment that is time 0 in `recording.mov`.
    public var recordingStart: Date

    /// How long the recording is, in seconds. Nil in takes from before it was saved.
    public var duration: Double? = nil

    /// Maestro's driver log, read again on export while it still exists (Maestro deletes its
    /// output after 14 days).
    public var driverLog: String?

    /// The touches read from the driver log at the end of the take, used once the log is gone.
    public var touches: [Touch]

    /// The beat the flow said its touches were on, for a click track. Nil if it didn't.
    public var beat: Beat? = nil

    /// Nil if the take was stopped before the flow finished.
    public var passed: Bool?

    /// The version of what ran the test: Maestro's, or for a UI test, Xcode's.
    public var runnerVersion: String

    /// The version of the tool the device comes from: Xcode's, or the Android emulator's.
    public var deviceToolVersion: String
    public var tapCapVersion: String

    /// The TapCap file's settings when the take was recorded. A record only: exports use the
    /// TapCap file as it is now. Nil if a saved copy couldn't be read, which never stops the
    /// take from loading.
    public var settings: TapCapSettings?

    /// The settings the touch overlay and combined video were last rendered with; nil before that.
    public var exportedSettings: TapCapSettings?

    /// What TapCap warned about while recording the take. Warnings about its videos aren't saved: `Take.warnings`
    /// works them out. The test's own output is beside it, in `Take.outputFileName`.
    public var warnings: [String]?
}

/// The device a take was recorded on, as it was then.
public struct TakeDevice: Equatable, Codable, Sendable {

    /// The device's ID: a simulator's UDID, an emulator's adb serial number.
    public var udid: String
    public var name: String
    public var deviceType: String

    /// Nil in takes from before Android, which were all made on iOS simulators.
    public var platform: DevicePlatform?

    public init(device: any Device) {
        self.udid = device.id
        self.name = device.name
        self.deviceType = device.deviceType
        self.platform = device.platform
    }
}
