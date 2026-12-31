//
//  TakeEvent.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

public enum TakePhase: String, Codable, Sendable {
    case building

    /// The server a flow's scripts move the finger with is starting (`MaestroTouchServer`), before the test's tool does.
    case preparing

    /// The test's tool is starting up, which can take several seconds. The test hasn't begun.
    case starting
    case recording
    case running
    case stopping
    case rendering
    case done
}

/// What a take reports while it runs.
public enum TakeEvent: Sendable {
    case phase(TakePhase)

    /// The wall-clock moment recording began: time 0 for the touches' `start`.
    case recordingStarted(Date)

    /// A line of the test's output.
    case output(String)

    /// A touch read during the take, in video time. A touch is reported again with the same ID
    /// as more of it is read (a swipe as it moves).
    case touch(Touch, id: Int)

    case warning(String)

    /// Rendering progress, 0 to 1.
    case progress(Double)
}
