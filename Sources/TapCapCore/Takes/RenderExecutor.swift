//
//  RenderExecutor.swift
//  TapCap
//
//  Created on 12/28/26.
//

import Foundation

/// Runs a render on a thread of its own. Reading a video's frames holds its thread until macOS has decoded them, and
/// macOS needs a thread for that, too. On the few that Swift's async code shares, enough renders at once would take
/// them all, and wait for each other forever.
final class RenderExecutor: TaskExecutor {
    private let queue = DispatchQueue(label: "TapCap render", qos: .userInitiated)

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)

        self.queue.async {
            job.runSynchronously(on: self.asUnownedTaskExecutor())
        }
    }
}
