//
//  ManualRunner.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// Records touches made by hand: nothing runs, and the take records until it's stopped. A test
/// touching the screen would be recorded too, but nothing left running stops the take from starting.
public struct ManualRunner: TestRunner {
    public let file: TapCapFile

    public init(file: TapCapFile) {
        self.file = file
    }

    public func checkTarget() throws {
    }

    /// What's being driven is the device, so its tool's version is the one that matters.
    public func toolVersion(device: any Device) async throws -> ToolVersion {
        return try await device.toolVersion()
    }

    public func makeRun(device: any Device) throws -> any TestRun {
        return ManualRun(deviceName: device.name)
    }
}

/// A take made by hand: it runs until it's stopped.
final class ManualRun: TestRun, @unchecked Sendable {
    private let deviceName: String
    private let lock = NSLock()
    private var stopped = false

    init(deviceName: String) {
        self.deviceName = deviceName
    }

    func start(line: @escaping @Sendable (String) -> Void) throws {
        line("Recording. Use \(self.deviceName), then stop the take.")
    }

    func interrupt() {
        self.lock.withLock {
            self.stopped = true
        }
    }

    /// Waits until stopped. There's nothing to pass or fail.
    func wait() async -> Bool {
        while !self.isStopped() {
            try? await Task.sleep(for: .milliseconds(50))
        }

        return true
    }

    private func isStopped() -> Bool {
        return self.lock.withLock {
            return self.stopped
        }
    }
}
