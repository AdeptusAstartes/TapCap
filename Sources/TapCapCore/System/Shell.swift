//
//  Shell.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation

public struct ShellError: Error, CustomStringConvertible {
    public var command: String
    public var status: Int32
    public var output: String

    public var description: String {
        let detail = self.output.isEmpty ? "exit status \(self.status)" : self.output
        return "\(self.command) failed: \(detail)"
    }
}

/// Runs short commands and collects their output.
public enum Shell {

    /// Runs a command to completion. Throws if it exits with an error.
    ///
    /// - Parameter variables: environment variables to add or replace.
    @discardableResult
    public static func run(executable: String, arguments: [String], variables: [String: String] = [:]) async throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = Self.environment.merging(variables) { usual, given in
            return given
        }

        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        process.standardInput = FileHandle.nullDevice

        // The exit is reported by a termination handler set before the process starts, never by
        // waitUntilExit(): that spins the current thread's run loop, and on a Swift concurrency
        // thread it can miss the exit and wait forever.
        let exited = AsyncStream<Int32>.makeStream()
        process.terminationHandler = { finished in
            exited.continuation.yield(finished.terminationStatus)
            exited.continuation.finish()
        }

        try process.run()

        // Read before waiting, so a large output can't fill the pipe and stall the process.
        let outputReader = Task.detached {
            return output.fileHandleForReading.readDataToEndOfFile()
        }
        let errorReader = Task.detached {
            return errors.fileHandleForReading.readDataToEndOfFile()
        }
        let data = await outputReader.value
        let errorData = await errorReader.value
        var status: Int32 = 0

        for await code in exited.stream {
            status = code
        }

        if status != 0 {
            let message = String(decoding: errorData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let name = ([URL(fileURLWithPath: executable).lastPathComponent] + arguments.prefix(2)).joined(separator: " ")
            throw ShellError(command: name, status: status, output: message)
        }

        return String(decoding: data, as: UTF8.self)
    }

    /// The environment for child processes. An app started from Finder gets a bare PATH, so the
    /// usual install folders are added (Homebrew, Maestro's installer).
    static var environment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extra = ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.maestro/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        var path = (environment["PATH"] ?? "").split(separator: ":").map { part in
            return String(part)
        }

        for folder in extra where !path.contains(folder) {
            path.append(folder)
        }

        environment["PATH"] = path.joined(separator: ":")

        // The first adb command starts adb's server, which searches the local network for phones on Wi-Fi unless
        // it's told not to. macOS then asks whether TapCap may find devices on the network, and TapCap only uses
        // emulators on this Mac.
        environment["ADB_MDNS"] = "0"
        return environment
    }

    /// The first executable with this name on the PATH (as extended by `environment`).
    public static func find(executable name: String) -> String? {
        let path = Self.environment["PATH"] ?? ""

        for folder in path.split(separator: ":") {
            let candidate = "\(folder)/\(name)"

            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }

        return nil
    }
}
