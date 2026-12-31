//
//  StreamingProcess.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// A long-running child process whose output arrives line by line.
final class StreamingProcess: @unchecked Sendable {
    let process = Process()
    private let lock = NSLock()
    private var buffer = LineBuffer()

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

            // Paused, it would never notice.
            self.resume()
        }
    }

    /// Freezes the process where it is.
    func pause() {
        if self.process.isRunning {
            kill(self.process.processIdentifier, SIGSTOP)
        }
    }

    /// Lets a paused process go on. Does nothing to one that's running.
    func resume() {
        if self.process.isRunning {
            kill(self.process.processIdentifier, SIGCONT)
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
        let lines = self.lock.withLock {
            return self.buffer.lines(adding: data)
        }

        for text in lines {
            line(text)
        }
    }

    private func flush(line: (String) -> Void) {
        let rest = self.lock.withLock {
            return self.buffer.rest()
        }

        if let rest {
            line(rest)
        }
    }
}
