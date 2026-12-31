//
//  MaestroRunner.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation

/// Runs a Maestro flow. Maestro's iOS driver stays running after `maestro test` exits, and a
/// leftover one makes the next take fail, so the runner stops the one it started and asks
/// before a take about one that's already running.
public struct MaestroRunner: TestRunner {
    public let file: TapCapFile

    public init(file: TapCapFile) {
        self.file = file
    }

    public func checkTarget() throws {
        try self.file.checkFlow()
    }

    public func toolVersion(device: any Device) async throws -> ToolVersion {
        return ToolVersion(title: "Maestro", version: try await Maestro.version())
    }

    public func leftoverProblem(device: any Device) async -> String? {
        guard await device.runningDriver() != nil else {
            return nil
        }

        return "A Maestro driver is already running on \(device.name) (from Maestro Studio, the Maestro MCP, or an earlier run). The take would fail with \"iOS driver not ready in time\" until it's stopped."
    }

    public var canPause: Bool {
        return true
    }

    public func prepares(device: any Device) -> Bool {
        return device.platform == .iOS && MaestroTouchServer.isUsed(by: self.file.flowURL)
    }

    public func makeRun(device: any Device) async throws -> any TestRun {
        let flow = self.file.flowURL

        guard MaestroTouchServer.isUsed(by: flow) else {
            return try Maestro.test(flow: flow, udid: device.id)
        }

        guard device.platform == .iOS else {
            throw MaestroTouchError.iOSOnly
        }

        return try Maestro.test(flow: flow, udid: device.id, touchServer: try await MaestroTouchServer.start(udid: device.id))
    }

    /// Stops the driver this take started, or the next take fails.
    public func cleanUp(device: any Device) async {
        await self.stopLeftover(device: device)
    }
}
