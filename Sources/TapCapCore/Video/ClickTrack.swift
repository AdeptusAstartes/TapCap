//
//  ClickTrack.swift
//  TapCap
//
//  Created on 12/30/26.
//

import Foundation

/// A steady click through a whole video, to hear whether its touches are on the beat. Every fourth click is higher,
/// counting from the first beat.
public struct ClickTrack: Sendable {

    /// Seconds into the video.
    let firstBeat: Double

    /// Seconds from one beat to the next.
    let interval: Double

    private static let length = 0.03

    /// The sound at one moment, from -1 to 1: a short tone that fades quickly.
    func level(at time: Double) -> Double {
        let beat = ((time - self.firstBeat) / self.interval).rounded(.down)
        let elapsed = time - self.firstBeat - beat * self.interval

        if elapsed > Self.length {
            return 0
        }

        let pitch = beat.truncatingRemainder(dividingBy: 4) == 0 ? 1600.0 : 1000.0
        return 0.7 * sin(2 * .pi * pitch * elapsed) * exp(-elapsed / 0.007)
    }
}
