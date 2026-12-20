//
//  CLIRun.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation

/// A running `tapcap` command.
final class CLIRun: @unchecked Sendable {

    /// What the command reports, as it's printed. Ends when the command exits.
    let events: AsyncStream<CommandEvent>

    private let process: Process

    init(events: AsyncStream<CommandEvent>, process: Process) {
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
