//
//  ScreenRecording.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// A recording of a device's screen. One recording is started and stopped once.
public protocol ScreenRecording: Sendable {
    var url: URL { get }

    /// Starts recording and returns the wall-clock moment that is time 0 in the video: the sync point
    /// between the video and the touches. It has to be exact to a frame or so.
    func start() async throws -> Date

    /// Asks the recording to stop, without waiting for the file to be finished. Safe to call more than
    /// once, and from any thread.
    func interrupt()

    /// Stops recording and waits for the file to be finished.
    func stop() async
}
