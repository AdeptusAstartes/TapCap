//
//  CLIManager.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import Foundation

/// One line of the CLI's `--json` output (see `JSONEvent` in the CLI).
struct CLIEvent: Decodable, Sendable {
    var event: String
    var phase: String?
    var line: String?
    var touch: Touch?
    var progress: Double?
    var message: String?
    var take: String?
    var passed: Bool?
    var touches: Int?
    var files: [String]?
    var devices: [SimulatorDevice]?
    var takes: [CLITake]?
    var time: Date?
}

/// A take, as `adept list --json` gives it.
struct CLITake: Decodable, Equatable, Identifiable, Sendable {
    var folder: String
    var recordingStart: Date
    var device: String
    var passed: Bool?
    var touches: Int
    var exported: Bool
    var exportedSettings: AdeptSettings?

    var id: String {
        return self.folder
    }

    var name: String {
        return URL(fileURLWithPath: self.folder).lastPathComponent
    }
}

struct CLIError: Error, CustomStringConvertible {
    var description: String
}

/// A running `adept` command.
final class CLIRun: @unchecked Sendable {
    let events: AsyncStream<CLIEvent>
    private let process: Process

    init(events: AsyncStream<CLIEvent>, process: Process) {
        self.events = events
        self.process = process
    }

    /// What Ctrl-C would do: a take stops early and keeps what was recorded.
    func interrupt() {
        if self.process.isRunning {
            self.process.interrupt()
        }
    }
}

/// Runs the `adept` command-line tool bundled with the app, so the app and the CLI do the same
/// thing by construction. Not a singleton: it keeps no state.
final class CLIManager: Sendable {

    /// The `adept` inside the app (Contents/Helpers/adept).
    var executable: URL {
        return Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/adept")
    }

    /// Starts `adept <arguments> --json`. Events arrive as they're printed; the stream ends when
    /// the command exits. A non-zero exit without an "error" event ends with one made up here.
    func run(arguments: [String]) throws -> CLIRun {
        let process = Process()
        process.executableURL = self.executable
        process.arguments = arguments + ["--json"]
        process.standardInput = FileHandle.nullDevice

        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors

        let (stream, continuation) = AsyncStream<CLIEvent>.makeStream()
        let reader = LineReader()

        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData

            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }

            for line in reader.lines(adding: data) {
                if let event = Self.decode(line: line) {
                    continuation.yield(event)
                }
            }
        }

        process.terminationHandler = { finished in

            // Whatever's left in the pipe, then the end.
            output.fileHandleForReading.readabilityHandler = nil
            let rest = output.fileHandleForReading.readDataToEndOfFile()

            for line in reader.lines(adding: rest + Data([10])) {
                if let event = Self.decode(line: line) {
                    continuation.yield(event)
                }
            }

            if finished.terminationStatus != 0 && !reader.sawError {
                let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                continuation.yield(CLIEvent(event: "error", message: message.isEmpty ? "adept exited with status \(finished.terminationStatus)." : message))
            }

            continuation.finish()
        }

        try process.run()
        return CLIRun(events: stream, process: process)
    }

    /// Runs a command to the end and returns its "result" (or "takes") event.
    func result(arguments: [String]) async throws -> CLIEvent {
        let run = try self.run(arguments: arguments)
        var result: CLIEvent?

        for await event in run.events {
            if event.event == "error" {
                throw CLIError(description: event.message ?? "Something went wrong.")
            }

            if event.event == "result" || event.event == "takes" {
                result = event
            }
        }

        guard let result else {
            throw CLIError(description: "adept finished without a result.")
        }

        return result
    }

    /// The takes of an Adept file, newest first.
    func takes(file: URL) async throws -> [CLITake] {
        return try await self.result(arguments: ["list", file.path]).takes ?? []
    }

    private static func decode(line: String) -> CLIEvent? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
                return date
            }

            return try Date(text, strategy: .iso8601)
        }

        return try? decoder.decode(CLIEvent.self, from: Data(line.utf8))
    }
}

/// Splits a byte stream into lines, and notes whether an error event went by.
private final class LineReader: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()
    private(set) var sawError = false

    func lines(adding data: Data) -> [String] {
        self.lock.lock()

        defer {
            self.lock.unlock()
        }

        self.buffer.append(data)
        var lines: [String] = []

        while let newline = self.buffer.firstIndex(of: 10) {
            let line = String(decoding: self.buffer[self.buffer.startIndex..<newline], as: UTF8.self)
            self.buffer.removeSubrange(self.buffer.startIndex...newline)

            if line.isEmpty {
                continue
            }

            if line.contains("\"event\":\"error\"") {
                self.sawError = true
            }

            lines.append(line)
        }

        return lines
    }
}
