//
//  XCUITestRunner.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// Runs an XCUITest. The tests are built first (`xcodebuild build-for-testing`), before recording
/// starts, so the build isn't in the video; then `xcodebuild test-without-building` runs only the
/// chosen test, class, or target, and exits when it's done, leaving nothing to clean up.
/// Builds use Xcode's usual DerivedData, so they're as quick as building in Xcode.
public struct XCUITestRunner: TestRunner {
    public let file: TapCapFile

    public var platforms: [DevicePlatform] {
        return RunnerKind.xcuitest.platforms
    }

    public var builds: Bool {
        return true
    }

    public init(file: TapCapFile) {
        self.file = file
    }

    public func checkTarget() throws {
        try self.file.checkProject()
    }

    /// XCUITest is part of Xcode, as the simulator is.
    public func toolVersion(device: any Device) async throws -> ToolVersion {
        return try await device.toolVersion()
    }

    /// Another XCTest runner on the device (Maestro's driver, or a test still running) would
    /// collide with this one.
    public func leftoverProblem(device: any Device) async -> String? {
        guard await device.runningDriver() != nil else {
            return nil
        }

        return "An XCTest runner is already running on \(device.name): Maestro's driver (from Maestro Studio, the Maestro MCP, or an earlier run) or another test. The UI test can't run until it's stopped."
    }

    public func build(device: any Device, line: @escaping @Sendable (String) -> Void) async throws {
        let build = StreamingProcess(executable: "/usr/bin/xcrun", arguments: ["xcodebuild", "build-for-testing", "-quiet"]
                                     + XcodeProjectManager.arguments(project: self.file.projectURL, scheme: self.file.settings.scheme)
                                     + ["-destination", "id=\(device.id)"])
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

    public func makeRun(device: any Device) throws -> any TestRun {
        return ProcessTestRun(executable: "/usr/bin/xcrun", arguments: ["xcodebuild", "test-without-building"]
                              + XcodeProjectManager.arguments(project: self.file.projectURL, scheme: self.file.settings.scheme)
                              + ["-destination", "id=\(device.id)", "-only-testing:\(self.file.settings.test)"]) { line in
            return Self.saysTestBegan(line: line)
        }
    }

    /// Whether a line of xcodebuild's output says a test has begun, once the test runner is up:
    /// "Test Case '-[GesturesUITests.GesturesUITests testLikeTwice]' started.", or, run in parallel,
    /// "Test case 'GesturesUITests.testLikeTwice()' started on 'Clone 1 of iPhone 18 Pro'".
    static func saysTestBegan(line: String) -> Bool {
        return line.contains(/^Test [Cc]ase '.+' started/)
    }
}
