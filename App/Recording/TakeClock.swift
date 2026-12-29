//
//  TakeClock.swift
//  TapCap
//
//  Created on 12/29/26.
//

import Foundation

/// How long a take has been recording, or a preview running, not counting while it's paused.
struct TakeClock: Equatable {

    /// When it was last started, or nil while it's stopped.
    private(set) var runningSince: Date?

    /// The time counted before that, in seconds.
    private var counted = 0.0

    init(start: Date) {
        self.runningSince = start
    }

    mutating func stop(at time: Date = Date()) {
        self.counted = self.elapsed(at: time)
        self.runningSince = nil
    }

    /// Goes on from where it was stopped.
    mutating func resume(at time: Date = Date()) {
        if self.runningSince == nil {
            self.runningSince = time
        }
    }

    /// The time counted by a moment, in seconds.
    func elapsed(at time: Date) -> Double {
        guard let runningSince = self.runningSince else {
            return self.counted
        }

        return self.counted + max(0, time.timeIntervalSince(runningSince))
    }
}
