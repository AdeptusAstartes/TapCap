//
//  CLIRun.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import Foundation

/// A running `tapcap` command, or what an AI agent is having `tapcap` do.
final class CLIRun: Sendable {

    /// What the command reports, as it's printed. Ends when the command exits.
    let events: AsyncStream<CommandEvent>

    private let stop: @Sendable () -> Void

    init(events: AsyncStream<CommandEvent>, stop: @escaping @Sendable () -> Void) {
        self.events = events
        self.stop = stop
    }

    /// What Ctrl-C would do: a take stops early and keeps what was recorded.
    func interrupt() {
        self.stop()
    }
}
