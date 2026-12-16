//
//  Shell.swift
//  Adept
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
enum Shell {

    /// Runs a command to completion. Throws if it exits with an error.
    @discardableResult
    static func run(executable: String, arguments: [String]) async throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = Self.environment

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
        return environment
    }

    /// The first executable with this name on the PATH (as extended by `environment`).
    static func find(executable name: String) -> String? {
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

/// A long-running child process whose output arrives line by line.
final class StreamingProcess: @unchecked Sendable {
    let process = Process()
    private let lock = NSLock()
    private var buffer = Data()

    init(executable: String, arguments: [String]) {
        self.process.executableURL = URL(fileURLWithPath: executable)
        self.process.arguments = arguments
        self.process.environment = Shell.environment
        self.process.standardInput = FileHandle.nullDevice
    }

    /// Starts the process. Each line of standard output and standard error goes to `line`, on a
    /// background thread.
    func start(line: @escaping @Sendable (String) -> Void) throws {
        let pipe = Pipe()
        self.process.standardOutput = pipe
        self.process.standardError = pipe

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData

            guard let self else {
                return
            }

            if data.isEmpty {
                handle.readabilityHandler = nil
                self.flush(line: line)
                return
            }

            self.append(data: data, line: line)
        }

        try self.process.run()
    }

    var isRunning: Bool {
        return self.process.isRunning
    }

    /// Sends SIGINT, what Ctrl-C would.
    func interrupt() {
        if self.process.isRunning {
            self.process.interrupt()
        }
    }

    /// Waits for the process to exit and returns its exit status.
    func wait() async -> Int32 {
        while self.process.isRunning {
            try? await Task.sleep(for: .milliseconds(50))
        }

        return self.process.terminationStatus
    }

    private func append(data: Data, line: (String) -> Void) {
        var lines: [String] = []
        self.lock.lock()
        self.buffer.append(data)

        while let newline = self.buffer.firstIndex(of: 10) {
            let lineData = self.buffer[self.buffer.startIndex..<newline]
            lines.append(String(decoding: lineData, as: UTF8.self))
            self.buffer.removeSubrange(self.buffer.startIndex...newline)
        }

        self.lock.unlock()

        for text in lines {
            line(text)
        }
    }

    private func flush(line: (String) -> Void) {
        self.lock.lock()
        let rest = String(decoding: self.buffer, as: UTF8.self)
        self.buffer.removeAll()
        self.lock.unlock()

        if !rest.isEmpty {
            line(rest)
        }
    }
}
