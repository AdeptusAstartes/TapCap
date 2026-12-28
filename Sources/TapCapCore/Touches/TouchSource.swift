//
//  TouchSource.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// Where a take's touches come from. A source watches while the test runs, so touches can be
/// shown live, and gives the take's touches once the test is over (before the runner cleans up,
/// since what it reads may belong to what the runner stops).
public protocol TouchSource: AnyObject, Sendable {

    /// Gets ready before recording starts (a log stream takes a moment to start receiving).
    func prepare() async throws

    /// Reports touches as they're read, until the task is cancelled. A touch is reported again,
    /// with the same ID, each time more of it is read (a swipe as it moves).
    ///
    /// - Parameters:
    ///   - recordingStart: the wall-clock moment that is time 0 in the recording.
    ///   - scale: video pixels per screen point.
    func watch(recordingStart: Date, scale: Double, touch: @escaping @Sendable (Int, Touch) -> Void) async

    /// The take's touches, in video time.
    func finish(recordingStart: Date, duration: Double, scale: Double) async -> TouchReading

    /// Stops what `prepare` started, when the take ends early with an error.
    func stop()
}

extension TouchSource {

    /// How often a source checks for new samples while it watches. Often enough that a swipe moves on every frame
    /// of the live view: a finger's position is logged about 60 times a second.
    static var watchInterval: Duration {
        return .milliseconds(10)
    }

    public func prepare() async throws {
    }

    public func stop() {
    }
}

/// What a touch source read.
public struct TouchReading: Sendable {
    public var touches: [Touch]

    /// The log the touches were read from, if it can be read again later (so parser fixes apply
    /// to older takes).
    public var log: URL?

    /// Why there are no touches, when the source couldn't read anything at all.
    public var problem: String?

    /// Things to tell the person that didn't stop the touches being read.
    public var warnings: [String] = []

    public init(touches: [Touch], log: URL? = nil, problem: String? = nil) {
        self.touches = touches
        self.log = log
        self.problem = problem
    }
}
