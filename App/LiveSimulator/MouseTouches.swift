//
//  MouseTouches.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import CoreGraphics

/// Touches made with the mouse on the Live Simulator: click to tap, drag to swipe, hold for a long
/// press. Points are in video pixels, and times in seconds on whatever clock the caller keeps.
struct MouseTouches {

    // A press shorter than this, that doesn't move, is a tap; longer is a long press.
    private static let longPressThreshold = 0.35

    // A press that moves this far (in view points) is a swipe.
    private static let swipeThreshold = 8.0

    // Touches made, still on screen.
    private var finished: [Touch] = []

    // The one being made right now, and where it started, in view points.
    private var pressing: Touch?
    private var pressStart = CGPoint.zero

    /// Whether the mouse is down.
    var isPressing: Bool {
        return self.pressing != nil
    }

    /// The mouse went down (the first call) or moved.
    mutating func pressed(at pixel: VideoPoint, viewPoint: CGPoint, time: Double) {
        guard var touch = self.pressing else {
            self.pressStart = viewPoint
            var touch = Touch(kind: .longPress, start: time, from: pixel, to: pixel, move: 0)
            touch.path = [PathPoint(time: 0, point: pixel)]
            self.pressing = touch
            return
        }

        // Far enough, and the press becomes a swipe.
        if hypot(viewPoint.x - self.pressStart.x, viewPoint.y - self.pressStart.y) >= Self.swipeThreshold {
            touch.kind = .swipe
        }

        if touch.kind == .swipe {
            touch.to = pixel

            // The path as drawn, so the indicator and trail follow the mouse, curves and all.
            touch.path?.append(PathPoint(time: time - touch.start, point: pixel))
        }

        self.pressing = touch
    }

    /// The mouse went up: the touch is finished and plays out its ending.
    mutating func released(time: Double) {
        guard var touch = self.pressing else {
            return
        }

        // Lifted now, for real: no moment-from-now lead like a held press gets.
        touch.move = max(time - touch.start, 0)

        if touch.kind == .longPress && touch.move < Self.longPressThreshold {
            touch.kind = .tap
            touch.move = 0
        }

        self.finished.append(touch)
        self.pressing = nil
    }

    /// The touches to draw at a moment, forgetting the ones whose endings have played out.
    mutating func touches(at time: Double, style: TouchStyle) -> [Touch] {
        let composer = TouchComposer(style: style)

        self.finished.removeAll { touch in
            return composer.endTime(of: touch) < time
        }

        guard var held = self.pressing else {
            return self.finished
        }

        // The finger is still down, so it's drawn as lifting a moment from now (pushed back every
        // frame); drawn as lifting right now, anything that happens while a finger is held, like
        // Charge gathering, would never show.
        held.move = max(time - held.start, 0) + 0.5
        return self.finished + [held]
    }
}
