//
//  TakeRender.swift
//  TapCap
//
//  Created on 12/26/26.
//

import Foundation
import Synchronization

/// One render of a take, which can be stopped from anywhere: Ctrl-C, or Stop in the app. Stopped, it leaves the take as
/// it was.
public final class TakeRender: Sendable {
    private struct State {
        var task: Task<TakeExporter.Exported, any Error>?
        var isStopped = false
    }

    private let state = Mutex(State())

    public var hasBegun: Bool {
        return self.state.withLock { state in
            return state.task != nil
        }
    }

    public init() {
    }

    /// Renders the take. Returns nil if it was stopped. Called once.
    ///
    /// - Parameter progress: the fraction done, 0 to 1.
    public func run(take: Take, settings: TapCapSettings, frameRate: Int, renderer: TouchRenderer,
                    progress: @escaping @Sendable (Double) -> Void) async throws -> TakeExporter.Exported? {
        let task = Task {
            return try await TakeExporter.export(take: take, settings: settings, frameRate: frameRate, renderer: renderer, progress: progress)
        }

        let isStopped = self.state.withLock { state in
            state.task = task
            return state.isStopped
        }

        if isStopped {
            task.cancel()
        }

        do {
            return try await task.value
        } catch is CancellationError {
            return nil
        }
    }

    public func stop() {
        let task = self.state.withLock { state in
            state.isStopped = true
            return state.task
        }

        task?.cancel()
    }
}
