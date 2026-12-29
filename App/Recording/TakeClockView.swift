//
//  TakeClockView.swift
//  TapCap
//
//  Created on 12/29/26.
//

import SwiftUI

/// A take's time so far, "0:21", counting up each second until it's stopped or paused.
struct TakeClockView: View {
    let clock: TakeClock

    var body: some View {
        if let runningSince = self.clock.runningSince {
            // Ticks when the time shown changes, which after a pause isn't on the second it was resumed.
            TimelineView(.periodic(from: runningSince.addingTimeInterval(-self.clock.elapsed(at: runningSince)), by: 1)) { context in
                self.text(seconds: self.clock.elapsed(at: context.date))
            }
        } else {
            self.text(seconds: self.clock.elapsed(at: Date()))
        }
    }

    private func text(seconds: Double) -> some View {
        // Rounded down, as a clock is.
        Text(Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: .minuteSecond)))
            .monospacedDigit()
    }
}
