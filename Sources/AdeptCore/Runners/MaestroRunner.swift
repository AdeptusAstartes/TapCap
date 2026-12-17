//
//  MaestroRunner.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

public enum MaestroError: Error, CustomStringConvertible {
    case notInstalled

    public var description: String {
        switch self {
        case .notInstalled:
            return "Maestro isn't installed (looked on the PATH and in ~/.maestro/bin). Adept needs it: https://docs.maestro.dev/getting-started/installing-maestro"
        }
    }
}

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
    public func makeTouchSource(device: SimulatorDevice) async -> any TouchSource {
        let driverLog = MaestroLogSource(udid: device.udid)

        guard let display = try? await Simulator.display(of: device) else {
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

/// A Maestro iOS driver running on a simulator: its `xcodebuild test-without-building` process
/// and the runner app inside the simulator. Maestro leaves these running after `maestro test`
/// exits, and a leftover one makes the next take fail ("iOS driver not ready in time").
public struct MaestroDriver: Equatable, Sendable {
    public var udid: String

    /// The `xcodebuild` processes and runner apps, for stopping.
    public var processIDs: [Int32]

    /// The `xcodebuild` process, whose standard output is the driver log.
    public var xcodebuildID: Int32?
}

/// Finds and runs Maestro. Adept never redirects Maestro's output or installs Maestro.
public enum Maestro {

    /// The Maestro versions Adept has been tested with. Others get a warning but still run.
    public static let testedVersions = ["2.14.0"]

    /// The `maestro` executable, on the PATH or in `~/.maestro/bin`.
    public static func executable() throws -> String {
        guard let path = Shell.find(executable: "maestro") else {
            throw MaestroError.notInstalled
        }

        return path
    }

    public static func version() async throws -> String {
        let output = try await Shell.run(executable: try self.executable(), arguments: ["--version"])
        let lines = output.split(whereSeparator: \.isNewline)
        return String(lines.last ?? "").trimmingCharacters(in: .whitespaces)
    }

    /// `maestro test --udid <udid> <flow>`, with its output streamed line by line.
    public static func test(flow: URL, udid: String) throws -> MaestroRun {
        let process = StreamingProcess(executable: try self.executable(), arguments: ["test", "--udid", udid, flow.path])
        return MaestroRun(process: process)
    }

    /// The Maestro driver running on a simulator, if there is one.
    public static func driver(udid: String) async throws -> MaestroDriver? {
        let output = try await Shell.run(executable: "/bin/ps", arguments: ["-axww", "-o", "pid=,command="])
        var driver = MaestroDriver(udid: udid, processIDs: [], xcodebuildID: nil)

        for line in output.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            guard let space = trimmed.firstIndex(of: " "), let processID = Int32(trimmed[..<space]) else {
                continue
            }

            let command = trimmed[space...]

            // The xcodebuild process's command line names the simulator's UDID (in its
            // -xctestrun path); the runner app lives in that simulator's folder.
            if command.contains("xcodebuild") && command.contains("test-without-building") && command.contains(udid) {
                driver.processIDs.append(processID)
                driver.xcodebuildID = processID
            } else if command.contains("maestro-driver-ios") && command.contains("CoreSimulator/Devices/\(udid)/") {
                driver.processIDs.append(processID)
            }
        }

        return driver.processIDs.isEmpty ? nil : driver
    }

    /// Stops a driver and waits (up to 5 s) for it to exit.
    public static func stop(driver: MaestroDriver) async {
        for processID in driver.processIDs {
            kill(processID, SIGTERM)
        }

        for _ in 0..<100 {
            let running = driver.processIDs.contains { processID in
                return kill(processID, 0) == 0
            }

            if !running {
                return
            }

            try? await Task.sleep(for: .milliseconds(50))
        }

        for processID in driver.processIDs {
            kill(processID, SIGKILL)
        }
    }

    /// The driver log (`xctest_runner_*.log`): the file the driver's `xcodebuild` writes its
    /// standard output to. Asking the OS for it is exact, unlike guessing from folders.
    public static func driverLog(of driver: MaestroDriver) async -> URL? {
        guard let processID = driver.xcodebuildID,
              let output = try? await Shell.run(executable: "/usr/sbin/lsof", arguments: ["-p", "\(processID)", "-a", "-d", "1", "-Fn"]) else {
            return nil
        }

        for line in output.split(whereSeparator: \.isNewline) where line.hasPrefix("n/") && line.hasSuffix(".log") {
            return URL(fileURLWithPath: String(line.dropFirst()))
        }

        return nil
    }

    /// The fallback when the driver's log couldn't be asked for: the newest driver log written
    /// since `since`, in the folder Maestro uses for single flow files (they ignore a workspace's
    /// `testOutputDir`): `$XDG_STATE_HOME/maestro/tests` or `~/.maestro/tests`.
    public static func newestDriverLog(since: Date) -> URL? {
        let folder: URL

        if let state = ProcessInfo.processInfo.environment["XDG_STATE_HOME"], !state.isEmpty {
            folder = URL(fileURLWithPath: state).appendingPathComponent("maestro/tests")
        } else {
            folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".maestro/tests")
        }

        let runs = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var newest: (url: URL, date: Date)?

        for run in runs {
            let files = (try? FileManager.default.contentsOfDirectory(at: run, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []

            for file in files where file.lastPathComponent.hasPrefix("xctest_runner_") && file.pathExtension == "log" {
                let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast

                if date >= since && (newest == nil || date > newest!.date) {
                    newest = (file, date)
                }
            }
        }

        return newest?.url
    }
}

/// One `maestro test` run.
public final class MaestroRun: TestRun {
    private let process: StreamingProcess

    init(process: StreamingProcess) {
        self.process = process
    }

    public func start(line: @escaping @Sendable (String) -> Void) throws {
        try self.process.start(line: line)
    }

    /// Stops the flow, as Ctrl-C would.
    public func interrupt() {
        self.process.interrupt()
    }

    /// Waits for the flow to end; true if it passed.
    public func wait() async -> Bool {
        return await self.process.wait() == 0
    }
}
