//
//  CLIManager.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation

struct CLIError: Error, CustomStringConvertible {
    var description: String
}

/// Runs the `tapcap` command-line tool bundled with the app, so the app and the CLI do the same
/// thing by construction. Each command the app uses is a method here, and answers with the
/// `CommandEvent`s the CLI prints. Not a singleton: it keeps no state.
final class CLIManager: Sendable {

    /// The `tapcap` inside the app (Contents/Helpers/tapcap).
    private var executable: URL {
        return Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/tapcap")
    }

    // MARK: - Takes
    /// Starts a take of a TapCap file on a simulator.
    ///
    /// - Parameters:
    ///   - previewing: only run it and report its touches, without recording.
    ///   - stoppingLeftover: stop what's already running on the simulator (a Maestro driver)
    ///     first. The person has to have agreed.
    func take(file: URL, udid: String, previewing: Bool, stoppingLeftover: Bool) throws -> CLIRun {
        var arguments = ["take", file.path, "--device", udid]

        if previewing {
            arguments.append("--preview")
        }

        if stoppingLeftover {
            arguments.append("--stop-running-driver")
        }

        return try self.run(arguments: arguments)
    }

    /// Starts rendering a take's touch overlay and combined video again, in the style of a TapCap file
    /// (nil: the one the take was made with, wherever that was).
    func render(take folder: String, file: URL?) throws -> CLIRun {
        return try self.run(arguments: ["overlay", folder] + (file.map { file in
            return ["--tapcap-file", file.path]
        } ?? []))
    }

    /// The takes of a TapCap file, newest first, and the ones that can't be read.
    func takes(file: URL) async throws -> (takes: [TakeSummary], unreadable: [UnreadableTake]) {
        return try await self.result(arguments: ["list", file.path]) { event in
            guard case .takes(let takes, let unreadable) = event else {
                return nil
            }

            return (takes, unreadable)
        }
    }

    /// Moves take folders to the Trash.
    /// Moves takes to the Trash, and returns where each one went, to put it back.
    func delete(takes folders: [String]) async throws -> [TrashedTake] {
        return try await self.result(arguments: ["delete"] + folders) { event -> [TrashedTake]? in
            guard case .deleted(let trashed) = event else {
                return nil
            }

            return trashed
        }
    }

    // MARK: - AI agents
    /// Calls `began` when an AI agent starts having `tapcap` do something, through its MCP server, for as long as the
    /// watcher is kept.
    func watchAgents(began: @escaping @MainActor () -> Void) -> FileWatcher {
        try? FileManager.default.createDirectory(at: AgentWork.folder, withIntermediateDirectories: true)
        return FileWatcher(paths: [AgentWork.folder], since: FileWatcher.now, latency: 0.2, changed: began)
    }

    /// Follows what an agent is having `tapcap` do, as if the app had started it.
    func follow(work: AgentWork) -> CLIRun {
        return CLIRun(events: work.events()) {
            work.stop()
        }
    }

    // MARK: - UI tests
    /// The schemes of an Xcode project or workspace.
    func schemes(project: URL) async throws -> [String] {
        return try await self.result(arguments: ["tests", project.path]) { event in
            guard case .schemes(let schemes) = event else {
                return nil
            }

            return schemes
        }
    }

    /// A scheme's tests, as -only-testing identifiers. The saved list is used if none of the files
    /// that decide it has changed; otherwise the tests are built for the simulator and listed.
    ///
    /// - Parameters:
    ///   - refresh: build even if nothing has changed.
    ///   - keepFailure: don't build again what failed last time if nothing has changed since.
    ///   - progress: every event along the way: the files to watch, and how the build is going.
    func tests(project: URL, scheme: String, udid: String?, refresh: Bool, keepFailure: Bool,
               progress: @escaping @MainActor (CommandEvent) -> Void) async throws -> [String] {
        var arguments = ["tests", project.path, "--scheme", scheme]

        if let udid {
            arguments += ["--device", udid]
        }

        if refresh {
            arguments.append("--refresh")
        }

        if keepFailure {
            arguments.append("--keep-failure")
        }

        return try await self.result(arguments: arguments) { event in
            await progress(event)

            guard case .tests(let tests) = event else {
                return nil
            }

            return tests
        }
    }

    // MARK: - Running
    /// Runs a command to its end and returns what `value` finds in its events. An error the command
    /// reports is thrown.
    @discardableResult
    private func result<Value>(arguments: [String], value: (CommandEvent) async -> Value?) async throws -> Value {
        var result: Value?

        for await event in try self.run(arguments: arguments).events {
            if case .error(let message) = event {
                throw CLIError(description: message)
            }

            result = await value(event) ?? result
        }

        guard let result else {
            throw CLIError(description: String(localized: .errorCliNoResult))
        }

        return result
    }

    /// Starts `tapcap <arguments> --json`. Events arrive as they're printed; the stream ends when
    /// the command exits. A command that fails without saying why ends with an error made up here.
    private func run(arguments: [String]) throws -> CLIRun {
        let process = Process()
        process.executableURL = self.executable
        process.arguments = arguments + ["--json"]
        process.standardInput = FileHandle.nullDevice

        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors

        let (events, continuation) = AsyncStream<CommandEvent>.makeStream()
        let exited = DispatchSemaphore(value: 0)

        process.terminationHandler = { finished in
            exited.signal()
        }

        // One thread reads everything the command prints, in order, until it closes its output;
        // only then, once it has also exited, does the stream end. (Reading with a readability
        // handler and ending in the termination handler raced: the stream could end while the
        // last line, often the result, was still being delivered, and it was lost.)
        Thread.detachNewThread {
            let handle = output.fileHandleForReading
            var buffer = LineBuffer()
            var sawError = false

            func report(line: String) {
                guard let event = CommandEvent.decode(line: line) else {
                    return
                }

                if case .error = event {
                    sawError = true
                }

                continuation.yield(event)
            }

            while true {
                let data = handle.availableData

                if data.isEmpty {
                    break
                }

                for line in buffer.lines(adding: data) {
                    report(line: line)
                }
            }

            if let line = buffer.rest() {
                report(line: line)
            }

            exited.wait()

            if process.terminationStatus != 0 && !sawError {
                let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                continuation.yield(.error(message.isEmpty ? String(localized: .errorCliExited(status: Int(process.terminationStatus))) : message))
            }

            continuation.finish()
        }

        do {
            try process.run()
        } catch {
            throw CLIError(description: String(localized: .errorCliCantRun(path: self.executable.path, reason: error.localizedDescription)))
        }

        return CLIRun(events: events, pause: { paused in
            if process.isRunning {
                kill(process.processIdentifier, paused ? SIGUSR1 : SIGUSR2)
            }
        }) {
            if process.isRunning {
                process.interrupt()
            }
        }
    }
}
