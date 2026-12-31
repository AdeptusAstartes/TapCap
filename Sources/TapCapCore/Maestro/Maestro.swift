//
//  Maestro.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

public enum MaestroError: Error, CustomStringConvertible {
    case notInstalled

    /// The one chosen in Settings isn't there anymore, or can't be run.
    case chosenIsMissing(String)

    /// What was picked in Settings doesn't answer as Maestro does.
    case notMaestro(String)

    public var description: String {
        switch self {
        case .notInstalled:
            return "TapCap can't find Maestro. It looked on the PATH, in Homebrew's folders, and in ~/.maestro/bin."

        case .chosenIsMissing(let path):
            return "The Maestro chosen in TapCap's Settings can't be run: \(path). Choose another in Settings, under Tools, or go back to Automatic."

        case .notMaestro(let path):
            return "This doesn't seem to be Maestro: \(path). Running it with --version should print its version. Choose the program named maestro, in the bin folder of a Maestro install."
        }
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

/// Finds and runs Maestro. TapCap never redirects Maestro's output or installs Maestro.
public enum Maestro {

    /// The `maestro` executable: the one chosen in Settings, or else the first on the PATH or in `~/.maestro/bin`.
    ///
    /// A chosen one that's gone is an error. Running another without a word would undo whatever it was chosen for.
    public static func executable(chosen: String? = TapCapState.load().maestroPath) throws -> String {
        if let chosen {
            guard FileManager.default.isExecutableFile(atPath: chosen) else {
                throw MaestroError.chosenIsMissing(chosen)
            }

            return chosen
        }

        guard let path = Shell.find(executable: "maestro") else {
            throw MaestroError.notInstalled
        }

        return path
    }

    public static func version() async throws -> String {
        return try await self.version(executable: try self.executable())
    }

    /// The version of the `maestro` at a path, or an error if it isn't one.
    public static func version(executable: String) async throws -> String {
        let output = try await Shell.run(executable: executable, arguments: ["--version"])
        let lines = output.split(whereSeparator: \.isNewline)
        let version = String(lines.last ?? "").trimmingCharacters(in: .whitespaces)

        // "2.14.0", or for one built from source, something like "2.15.0-SNAPSHOT".
        guard version.first?.isNumber == true else {
            throw MaestroError.notMaestro(executable)
        }

        return version
    }

    /// `maestro test --udid <udid> <flow>`, with its output streamed line by line.
    public static func test(flow: URL, udid: String) throws -> ProcessTestRun {
        return try self.test(flow: flow, udid: udid, touchServer: nil)
    }

    /// - Parameter touchServer: for a flow whose scripts move the finger. It's stopped when the flow ends.
    static func test(flow: URL, udid: String, touchServer: MaestroTouchServer?) throws -> ProcessTestRun {
        let variables = touchServer.map { server in
            return ["-e", "\(MaestroTouchServer.variable)=\(server.port)"]
        } ?? []

        return ProcessTestRun(executable: try self.executable(), arguments: ["test", "--udid", udid] + variables + [flow.path], testBegan: { line in
            return Self.saysFlowBegan(line: line)
        }, ended: {
            touchServer?.stop()
        })
    }

    /// Whether a line of `maestro test`'s output says the flow has begun, once Maestro and its driver are up:
    /// " > Flow Like twice", about 6 seconds in, a quarter of a second before the flow's first command.
    static func saysFlowBegan(line: String) -> Bool {
        return line.trimmingCharacters(in: .whitespaces).hasPrefix("> Flow")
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

                if date >= since && date > (newest?.date ?? .distantPast) {
                    newest = (file, date)
                }
            }
        }

        return newest?.url
    }
}
