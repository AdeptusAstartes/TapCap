//
//  MaestroRunner.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// Runs a Maestro flow. Maestro's iOS driver stays running after `maestro test` exits, and a
/// leftover one makes the next take fail, so the runner stops the one it started and asks
/// before a take about one that's already running.
public struct MaestroRunner: TestRunner {
    public let file: AdeptFile

    public var title: String {
        return "Maestro"
    }

    public var testedVersions: [String] {
        return Maestro.testedVersions
    }

    public init(file: AdeptFile) {
        self.file = file
    }

    public func checkTarget() throws {
        try self.file.checkFlow()
    }

    public func version() async throws -> String {
        return try await Maestro.version()
    }

    public func leftoverProblem(device: SimulatorDevice) async -> String? {
        guard (try? await Maestro.driver(udid: device.udid)) != nil else {
            return nil
        }

        return "A Maestro driver is already running on \(device.name) (from Maestro Studio, the Maestro MCP or an earlier run). The take would fail with \"iOS driver not ready in time\" until it's stopped."
    }

    public func stopLeftover(device: SimulatorDevice) async {
        if let driver = try? await Maestro.driver(udid: device.udid) {
            await Maestro.stop(driver: driver)
        }
    }

    public func makeRun(device: SimulatorDevice) throws -> any TestRun {
        return try Maestro.test(flow: self.file.flowURL, udid: device.udid)
    }

    /// The simulator's touch log (every touch with its real path), with Maestro's driver log as
    /// the backup when that can't be read.
    public func makeTouchSource(device: SimulatorDevice) async throws -> any TouchSource {
        let display = try? await Simulator.display(of: device)
        let driverLog = MaestroLogSource(udid: device.udid, display: display)

        guard let display else {
            return driverLog
        }

        return FallbackTouchSource(main: RecapTouchSource(udid: device.udid, display: display), mainName: "the simulator's touch log",
                                   backup: driverLog, backupName: "Maestro's driver log")
    }

    /// Stops the driver this take started, or the next take fails.
    public func cleanUp(device: SimulatorDevice) async {
        await self.stopLeftover(device: device)
    }
}
