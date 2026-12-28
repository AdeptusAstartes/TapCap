//
//  Job.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import Foundation
import Synchronization

/// Work that can outlast one call from an AI agent, which gives up on a tool after a minute or so: a take, a
/// render, or a build to list tests. It goes on between calls, and `check_progress` says how it's going.
final class Job: Sendable {
    private struct State {
        var step = "Starting"
        var progress: Double?
        var lines: [String] = []
        var warnings: [String] = []
        var result: Result<String, any Error>?
    }

    /// What it's doing: "recording LikeUITests".
    let title: String

    /// Stops it early, keeping what there is; nil if it can only be waited for.
    let stop: (@Sendable () -> Void)?

    /// What Stop in the app does: stops the take or, once it's being rendered, the rendering. Nil if there's neither.
    let interrupt: (@Sendable () -> Void)?

    private let state = Mutex(State())

    /// How it ended, or nil while it's going.
    var result: Result<String, any Error>? {
        return self.state.withLock { state in
            return state.result
        }
    }

    init(title: String, stop: (@Sendable () -> Void)?, interrupt: (@Sendable () -> Void)?) {
        self.title = title
        self.stop = stop
        self.interrupt = interrupt
    }

    func report(step: String) {
        self.state.withLock { state in
            state.step = step
            state.progress = nil
        }
    }

    func report(progress: Double) {
        self.state.withLock { state in
            state.progress = progress
        }
    }

    func report(warning: String) {
        self.state.withLock { state in
            state.warnings.append(warning)
        }
    }

    /// A line of the test's output. Only the last few are kept: the take saves them all.
    func report(line: String) {
        self.state.withLock { state in
            state.lines = (state.lines + [line]).suffix(15)
        }
    }

    func end(result: Result<String, any Error>) {
        self.state.withLock { state in
            state.result = result
        }
    }

    /// Waits for it to end, for as long as an AI agent surely waits for an answer, then says how it's going.
    /// Throws what it threw.
    func wait(seconds: Double = 40) async throws -> String {
        let deadline = ContinuousClock.now + .seconds(seconds)

        while self.result == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(200))
        }

        return try self.summary()
    }

    private func summary() throws -> String {
        let state = self.state.withLock { state in
            return state
        }
        let warnings = state.warnings.map { warning in
            return "Warning: \(warning)"
        }

        switch state.result {
        case .success(let text):
            return (warnings + [text]).joined(separator: "\n")

        case .failure(let error):
            let output = state.lines.isEmpty ? [] : ["The last of the output:"] + state.lines
            throw JobError.failed((warnings + [String(describing: error)] + output).joined(separator: "\n"))

        case nil:
            let progress = state.progress.map { progress in
                return " \(Int(progress * 100))%"
            } ?? ""
            let last = state.lines.last.map { line in
                return ["Last output: \(line)"]
            } ?? []
            return (["Still \(self.title). \(state.step)\(progress). Call check_progress to keep following it."] + warnings + last).joined(separator: "\n")
        }
    }
}

enum JobError: Error, CustomStringConvertible {
    case failed(String)
    case busy(String)
    case nothingRunning
    case cannotStop(String)
    case notRecordedHere(URL)

    var description: String {
        switch self {
        case .failed(let text):
            return text

        case .busy(let title):
            return "TapCap is still \(title). Call check_progress until it's finished, or stop_take to stop a take, then try again."

        case .nothingRunning:
            return "Nothing is running."

        case .cannotStop(let title):
            return "TapCap is \(title), which can't be stopped. Call check_progress until it's finished."

        case .notRecordedHere(let folder):
            return "\(folder.path) isn't a take you recorded since TapCap's server started, so only the person can move it to the Trash, in TapCap or the Finder. Nothing was moved."
        }
    }
}
