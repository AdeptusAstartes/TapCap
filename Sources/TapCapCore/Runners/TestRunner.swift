//
//  TestRunner.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// What runs the test during a take: Maestro, XCUITest, or nobody (touches made by hand). Each runner is one file that knows how to
/// check, start, stop, and clean up after its tool.
public protocol TestRunner: Sendable {

    /// Checks that what's to be run exists, throwing an error that says what's wrong.
    func checkTarget() throws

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

    /// Whether something the test needs is started first, by `makeRun`, which takes a few seconds.
    func prepares(device: any Device) -> Bool

    /// The test, ready to start on a device.
    func makeRun(device: any Device) async throws -> any TestRun

    /// Whether a run can be paused. Only if its steps come from the Mac one at a time: a test that runs on the
    /// device goes on without the tool that started it.
    var canPause: Bool { get }

    /// Cleans up what the test left running on the device, after its touches are read.
    func cleanUp(device: any Device) async
}

extension TestRunner {
    public var canPause: Bool {
        return false
    }

    public var builds: Bool {
        return false
    }

    public func prepares(device: any Device) -> Bool {
        return false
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

    /// Whether the run says, in its output, when the test itself begins (`saysTestBegan`). Its tool takes
    /// seconds to start up first (Maestro its driver, xcodebuild the test runner), so such a run is started
    /// before recording, and recording waits for the test, keeping the start-up out of the video. A run
    /// that doesn't say is recorded from before it starts.
    var announcesTest: Bool { get }

    /// Whether a line of the run's output says the test has begun.
    func saysTestBegan(line: String) -> Bool

    /// Starts the test; each line of its output goes to `line`.
    func start(line: @escaping @Sendable (String) -> Void) throws

    /// Stops the test, as Ctrl-C would.
    func interrupt()

    /// Holds the test before its next step, if its runner can (`TestRunner.canPause`), until `resume`.
    func pause()
    func resume()

    /// Waits for the test to end; true if it passed.
    func wait() async -> Bool
}

extension TestRun {
    public var announcesTest: Bool {
        return false
    }

    public func saysTestBegan(line: String) -> Bool {
        return false
    }

    public func pause() {
    }

    public func resume() {
    }
}

/// A test run that's one command-line process (`maestro test`, `xcodebuild test-without-building`):
/// it passes if the process exits with 0.
public final class ProcessTestRun: TestRun {
    private let process: StreamingProcess
    private let testBegan: (@Sendable (String) -> Bool)?
    private let ended: (@Sendable () -> Void)?

    /// - Parameters:
    ///   - testBegan: whether a line of the tool's output says the test has begun, if it says.
    ///   - ended: what to do once the tool has ended.
    init(executable: String, arguments: [String], testBegan: (@Sendable (String) -> Bool)? = nil, ended: (@Sendable () -> Void)? = nil) {
        self.process = StreamingProcess(executable: executable, arguments: arguments)
        self.testBegan = testBegan
        self.ended = ended
    }

    public var announcesTest: Bool {
        return self.testBegan != nil
    }

    public func saysTestBegan(line: String) -> Bool {
        return self.testBegan?(line) ?? false
    }

    public func start(line: @escaping @Sendable (String) -> Void) throws {
        try self.process.start(line: line)
    }

    public func interrupt() {
        self.process.interrupt()
    }

    public func pause() {
        self.process.pause()
    }

    public func resume() {
        self.process.resume()
    }

    public func wait() async -> Bool {
        let status = await self.process.wait()
        self.ended?()
        return status == 0
    }
}
