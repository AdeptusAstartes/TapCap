//
//  XCUITestRunner.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

/// Runs an XCUITest. The tests are built first (`xcodebuild build-for-testing`), before recording
/// starts, so the build isn't in the video; then `xcodebuild test-without-building` runs only the
/// chosen test, class or target. Touches come from the simulator's recap log, as for Maestro.
/// Builds use Xcode's usual DerivedData, so they're as quick as building in Xcode.
public struct XCUITestRunner: TestRunner {
    public let file: AdeptFile

    /// XCUITest is part of Xcode, so its version is Xcode's.
    public var title: String {
        return "Xcode"
    }

    public var testedVersions: [String] {
        return AdeptVersion.testedXcodeVersions
    }

    public var builds: Bool {
        return true
    }

    public init(file: AdeptFile) {
        self.file = file
    }

    public func checkTarget() throws {
        try self.file.checkProject()
    }

    public func version() async throws -> String {
        return await AdeptVersion.xcode()
    }

    /// Another XCTest runner on the device (Maestro's driver, or a test still running) would
    /// collide with this one.
    public func leftoverProblem(device: SimulatorDevice) async -> String? {
        guard (try? await Maestro.driver(udid: device.udid)) != nil else {
            return nil
        }

        return "An XCTest runner is already running on \(device.name): Maestro's driver (from Maestro Studio, the Maestro MCP or an earlier run) or another test. The UI test can't run until it's stopped."
    }

    public func stopLeftover(device: SimulatorDevice) async {
        if let driver = try? await Maestro.driver(udid: device.udid) {
            await Maestro.stop(driver: driver)
        }
    }

    public func build(device: SimulatorDevice, line: @escaping @Sendable (String) -> Void) async throws {
        let build = StreamingProcess(executable: "/usr/bin/xcrun", arguments: ["xcodebuild", "build-for-testing", "-quiet"]
                                     + XcodeProjectManager.arguments(project: self.file.projectURL, scheme: self.file.settings.scheme)
                                     + ["-destination", "id=\(device.udid)"])
        let output = OutputTail()

        try build.start { text in
            output.add(line: text)
            line(text)
        }

        // Stopping the take while it builds stops the build.
        let status = await withTaskCancellationHandler {
            return await build.wait()
        } onCancel: {
            build.interrupt()
        }

        try Task.checkCancellation()

        if status != 0 {
            throw XcodeProjectError.buildFailed(output.text())
        }
    }

    public func makeRun(device: SimulatorDevice) throws -> any TestRun {
        return ProcessTestRun(executable: "/usr/bin/xcrun", arguments: ["xcodebuild", "test-without-building"]
                              + XcodeProjectManager.arguments(project: self.file.projectURL, scheme: self.file.settings.scheme)
                              + ["-destination", "id=\(device.udid)", "-only-testing:\(self.file.settings.test)"])
    }

    public func makeTouchSource(device: SimulatorDevice) async throws -> any TouchSource {
        let display = try await Simulator.display(of: device)
        return RecapTouchSource(udid: device.udid, display: display)
    }

    /// `xcodebuild test-without-building` exits when the test is done, leaving nothing running.
    public func cleanUp(device: SimulatorDevice) async {
    }
}
