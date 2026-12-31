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
    private let pause: @Sendable (Bool) -> Void

    init(events: AsyncStream<CommandEvent>, pause: @escaping @Sendable (Bool) -> Void = { paused in }, stop: @escaping @Sendable () -> Void) {
        self.events = events
        self.stop = stop
        self.pause = pause
    }

    /// Holds a preview before its next step, or lets it go on.
    func set(paused: Bool) {
        self.pause(paused)
    }

    /// What Ctrl-C would do: a take stops early and keeps what was recorded.
    func interrupt() {
        self.stop()
    }
}
