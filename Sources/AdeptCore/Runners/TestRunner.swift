//
//  TestRunner.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

/// What runs the test during a take: Maestro, XCUITest, or nobody (touches made by hand). Each runner is one file that knows how to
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

    /// Whether the test is built before recording starts (so the build isn't in the video).
    var builds: Bool { get }

    /// Builds the test for the device; each line of output goes to `line`.
    func build(device: SimulatorDevice, line: @escaping @Sendable (String) -> Void) async throws

    /// The test, ready to start on a device.
    func makeRun(device: SimulatorDevice) throws -> any TestRun

    /// Where this take's touches come from.
    func makeTouchSource(device: SimulatorDevice) async throws -> any TouchSource

    /// Cleans up what the test left running on the device, after its touches are read.
    func cleanUp(device: SimulatorDevice) async
}

extension TestRunner {
    public var builds: Bool {
        return false
    }

    public func build(device: SimulatorDevice, line: @escaping @Sendable (String) -> Void) async throws {
    }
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

/// A test run that's one command-line process (`maestro test`, `xcodebuild test-without-building`):
/// it passes if the process exits with 0.
public final class ProcessTestRun: TestRun {
    private let process: StreamingProcess

    init(executable: String, arguments: [String]) {
        self.process = StreamingProcess(executable: executable, arguments: arguments)
    }

    public func start(line: @escaping @Sendable (String) -> Void) throws {
        try self.process.start(line: line)
    }

    public func interrupt() {
        self.process.interrupt()
    }

    public func wait() async -> Bool {
        return await self.process.wait() == 0
    }
}
