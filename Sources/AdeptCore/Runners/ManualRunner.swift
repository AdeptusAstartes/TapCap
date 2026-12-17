//
//  ManualRunner.swift
//  Adept
//
//  Created on 12/16/26.
//

import Foundation

/// Records touches made by hand in the Simulator: nothing runs; the take records until it's
/// stopped. Touches come from backboardd, which sees the mouse's touches (tested with Xcode 27's
/// Simulator only).
public struct ManualRunner: TestRunner {
    public let file: AdeptFile

    /// What's being driven is the Simulator, so the version that matters is Xcode's.
    public var title: String {
        return "Xcode"
    }

    public var testedVersions: [String] {
        return AdeptVersion.testedXcodeVersions
    }

    public init(file: AdeptFile) {
        self.file = file
    }

    public func checkTarget() throws {
    }

    public func version() async throws -> String {
        return await AdeptVersion.xcode()
    }

    /// A test touching the screen would be recorded too, but nothing stops a take from starting.
    public func leftoverProblem(device: SimulatorDevice) async -> String? {
        return nil
    }

    public func stopLeftover(device: SimulatorDevice) async {
    }

    public func makeRun(device: SimulatorDevice) throws -> any TestRun {
        return ManualRun()
    }

    public func makeTouchSource(device: SimulatorDevice) async throws -> any TouchSource {
        return BackBoardTouchSource(udid: device.udid)
    }

    public func cleanUp(device: SimulatorDevice) async {
    }
}

/// A take made by hand: it runs until it's stopped.
final class ManualRun: TestRun, @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false

    func start(line: @escaping @Sendable (String) -> Void) throws {
        line("Recording. Use the Simulator, then stop the take.")
    }

    func interrupt() {
        self.lock.lock()
        self.stopped = true
        self.lock.unlock()
    }

    /// Waits until stopped. There's nothing to pass or fail.
    func wait() async -> Bool {
        while !self.isStopped() {
            try? await Task.sleep(for: .milliseconds(50))
        }

        return true
    }

    private func isStopped() -> Bool {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        return self.stopped
    }
}
