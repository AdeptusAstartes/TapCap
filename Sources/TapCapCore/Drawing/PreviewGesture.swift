//
//  PreviewGesture.swift
//  TapCap
//
//  Created on 12/20/26.
//

import Foundation

/// A gesture the style previews repeat: the app's Touch Preview, and the showcase clips (`PreviewVideoWriter`).
/// Both draw the same touches, so the clips look like the app.
public enum PreviewGesture: String, CaseIterable, Sendable {
    case tap
    case longPress
    case swipe

    /// The stage's size in video pixels: room for the largest touch size (200 px) and the pulses, rings
    /// and flames that reach beyond it.
    public static let canvasSize = 500

    /// The pause after a gesture finishes, before the next starts, in seconds: long enough for each to be
    /// seen on its own, rather than as one restless loop.
    public static let pause = 1.5

    /// The gesture as a touch starting at `start`, in the middle of the stage.
    public func touch(start: Double = 0) -> Touch {
        let size = Double(Self.canvasSize)
        let center = VideoPoint(x: size / 2, y: size / 2)

        switch self {
        case .tap:
            return Touch(kind: .tap, start: start, from: center, to: center, move: 0)

        case .longPress:
            return Touch(kind: .longPress, start: start, from: center, to: center, move: 1)

        case .swipe:

            // Straight up the middle at about the pace of a Maestro scroll.
            return Touch(kind: .swipe, start: start, from: VideoPoint(x: size / 2, y: size * 0.78),
                         to: VideoPoint(x: size / 2, y: size * 0.22), move: 0.35)
        }
    }

    /// Gestures one after another in a style, each followed by the pause, and how long that takes: played
    /// again from the start, it loops without a jump.
    public static func sequence(gestures: [PreviewGesture], style: TouchStyle) -> (overlay: TouchOverlay, duration: Double) {
        let composer = TouchComposer(style: style)
        var touches: [Touch] = []
        var start = 0.0

        for gesture in gestures {
            let touch = gesture.touch(start: start)
            touches.append(touch)
            start += composer.endTime(of: touch) - touch.start + Self.pause
        }

        return (TouchOverlay(touches: touches, style: style), start)
    }
}
