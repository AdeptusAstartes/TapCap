//
//  TestRunner.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

/// What runs the test during a take: Maestro, for now. Each runner is one file that knows how to
/// check, start, stop and clean up after its tool, and where the take's touches come from.
public protocol TestRunner: Sendable {

    /// The tool's name, for messages ("Maestro").
    var title: String { get }

    /// The tool versions Adept has been tested with. Others get a warning but still run.
    var testedVersions: [String] { get }

    /// Checks that what's to be run exists, throwing an error that says what's wrong.
    func checkTarget() throws

    /// The tool's version, for the take's record and the untested-version warning.
    func version() async throws -> String

    /// Why a take on this device would fail because of something already running there, or nil
    /// if nothing is.
    func leftoverProblem(device: SimulatorDevice) async -> String?

    /// Stops what `leftoverProblem` found.
    func stopLeftover(device: SimulatorDevice) async

    /// The test, ready to start on a device.
    func makeRun(device: SimulatorDevice) throws -> any TestRun

    /// Where this take's touches come from.
    func makeTouchSource(device: SimulatorDevice) async -> any TouchSource

    /// Cleans up what the test left running on the device, after its touches are read.
    func cleanUp(device: SimulatorDevice) async
}

/// One run of a test.
public protocol TestRun: Sendable {

    /// Starts the test; each line of its output goes to `line`.
    func start(line: @escaping @Sendable (String) -> Void) throws

    /// Stops the test, as Ctrl-C would.
    func interrupt()

    /// Waits for the test to end; true if it passed.
    func wait() async -> Bool
}
