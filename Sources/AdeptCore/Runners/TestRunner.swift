//
//  TestRunner.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

/// What runs the test during a take: Maestro, XCUITest, or nobody (touches made by hand). Each runner is one file that knows how to
/// check, start, stop and clean up after its tool.
public protocol TestRunner: Sendable {

    /// What the runner's tests can run on.
    var platforms: [DevicePlatform] { get }

    /// Checks that what's to be run exists, throwing an error that says what's wrong.
    func checkTarget() throws

    /// The tool the runner needs, if it isn't installed: without it there can't be a take.
    func missingTool() -> MissingTool?

    /// The tool that runs the test, and its version. For what comes with the device (XCUITest with
    /// Xcode), that's the device's tool.
    func toolVersion(device: any Device) async throws -> ToolVersion

    /// Why a take on this device would fail because of something already running there, or nil
    /// if nothing is.
    func leftoverProblem(device: any Device) async -> String?

    /// Stops what `leftoverProblem` found.
    func stopLeftover(device: any Device) async

    /// Whether the test is built before recording starts (so the build isn't in the video).
    var builds: Bool { get }

    /// Builds the test for the device; each line of output goes to `line`.
    func build(device: any Device, line: @escaping @Sendable (String) -> Void) async throws

    /// The test, ready to start on a device.
    func makeRun(device: any Device) throws -> any TestRun

    /// Cleans up what the test left running on the device, after its touches are read.
    func cleanUp(device: any Device) async
}

extension TestRunner {
    public var platforms: [DevicePlatform] {
        return DevicePlatform.allCases
    }

    public var builds: Bool {
        return false
    }

    public func missingTool() -> MissingTool? {
        return nil
    }

    public func leftoverProblem(device: any Device) async -> String? {
        return nil
    }

    public func stopLeftover(device: any Device) async {
        if let driver = await device.runningDriver() {
            await Maestro.stop(driver: driver)
        }
    }

    public func build(device: any Device, line: @escaping @Sendable (String) -> Void) async throws {
    }

    public func cleanUp(device: any Device) async {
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
