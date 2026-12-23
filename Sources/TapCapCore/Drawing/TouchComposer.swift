//
//  TouchComposer.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation

/// Turns touches into what to draw for one moment of the video, using a `TouchStyle`.
///
/// Every touch shares the same life: it appears (pop or spring), stays while the finger is down
/// (a tap's `hold`, a swipe's travel), then fades and swells. The style (an `Indicator`) draws
/// that life its own way, and each effect that's on (a `TouchEffect`) adds to it. This type only
/// keeps the timing they share and puts the pieces together, back to front.
public struct TouchComposer: Sendable {
    public var style: TouchStyle

    public init(style: TouchStyle = TouchStyle()) {
        self.style = style
    }

    /// The style's indicator.
    public var indicator: any Indicator.Type {
        return self.style.indicator.indicator
    }

    /// When the touch has finished drawing, in video seconds.
    public func endTime(of touch: Touch) -> Double {
        let style = self.style
        var end = self.liftTime(of: touch) + style.timing.fadeOut

        if touch.kind != .swipe && style.pulse.enabled {
            end = max(end, style.pulse.delay + style.pulse.length)
        }

        end = self.indicator.endTime(of: touch, standard: end, in: self)

        for effect in style.activeEffects {
            if let effectEnd = effect.endTime(of: touch, in: self) {
                end = max(end, effectEnd)
            }
        }

        return touch.start + end
    }

    /// Appends what to draw for one touch at a moment in the video, back to front: the trail,
    /// pulse, and glow every style shares, what the effects draw under the indicator, the
    /// indicator, and what they draw over it. Then the color's opacity and the effects' finishing
    /// touches apply to every shape the touch drew.
    public func draw(touch: Touch, at now: Double, into frame: inout TouchFrame) {
        if now < touch.start || now > self.endTime(of: touch) {
            return
        }

        let moment = TouchMoment(composer: self, touch: touch, now: now)
        let indicator = self.indicator

        if !indicator.drawsSharedParts {
            indicator.draw(moment: moment, into: &frame)
            return
        }

        let first = frame.shapes.count

        if touch.kind == .swipe {
            StyleParts.drawTrail(moment: moment, into: &frame.shapes)
        }

        if touch.kind != .swipe && self.style.pulse.enabled {
            StyleParts.drawPulse(moment: moment, into: &frame.shapes)
        }

        let glowReplaced = moment.effects.contains { effect in
            return effect.replacesGlow
        }

        if indicator.hasGlow(style: self.style) && !glowReplaced {
            StyleParts.drawGlow(moment: moment, into: &frame.shapes)
        }

        for effect in moment.effects {
            effect.drawBehind(moment: moment, into: &frame.shapes)
        }

        indicator.draw(moment: moment, into: &frame)

        for effect in moment.effects {
            effect.draw(moment: moment, into: &frame)
        }

        let alpha = Float(self.style.rgbColor.alpha)

        for index in first..<frame.shapes.count {
            frame.shapes[index].time = Float(now)

            if alpha < 1 {
                frame.shapes[index].fill *= alpha
                frame.shapes[index].stroke *= alpha
            }

            for effect in moment.effects {
                effect.finish(shape: &frame.shapes[index])
            }
        }
    }

    // MARK: - Timing
    /// Where the finger is: swipes move in a straight line at an even pace, or along the path
    /// they were drawn.
    public func position(of touch: Touch, at now: Double) -> VideoPoint {
        if let path = touch.path, !path.isEmpty {
            return Self.position(on: path, at: now - touch.start)
        }

        let travel = self.travelTime(of: touch)

        if travel <= 0 {
            return touch.to
        }

        let progress = Motion.clamp(value: (now - touch.start) / travel)
        return VideoPoint(x: touch.from.x + (touch.to.x - touch.from.x) * progress,
                          y: touch.from.y + (touch.to.y - touch.from.y) * progress)
    }

    /// Seconds a swipe takes; 0 for anything else.
    public func travelTime(of touch: Touch) -> Double {
        if touch.kind != .swipe {
            return 0
        }

        // A drawn path takes exactly as long as it was drawn.
        if touch.path != nil {
            return touch.move
        }

        return max(touch.move, self.style.minimumSwipe)
    }

    /// Seconds after the touch starts that the finger lifts.
    public func liftTime(of touch: Touch) -> Double {
        switch touch.kind {
        case .tap:
            return self.style.timing.hold

        case .longPress:
            return touch.move

        case .swipe:
            return self.travelTime(of: touch)
        }
    }

    /// Size while appearing: eases in from `startScale`, or springs past full size and settles.
    public func appearScale(age: Double, timing: Timing) -> Double {
        let start = timing.startScale

        if !timing.spring {
            return start + (1 - start) * Motion.easeOut(value: age / timing.popIn)
        }

        // A damped spring that crosses full size at half the pop-in time and overshoots by
        // `springBounce` of the starting gap.
        let bounce = min(max(timing.springBounce, 0.01), 0.95)
        let damping = -log(bounce) / timing.popIn
        let frequency = Double.pi / timing.popIn
        return 1 - (1 - start) * exp(-damping * age) * cos(frequency * age)
    }

    /// Where a drawn path is a number of seconds in, interpolating between its points.
    static func position(on path: [PathPoint], at time: Double) -> VideoPoint {
        var previous = path[0]

        if time <= previous.time {
            return previous.point
        }

        for next in path.dropFirst() {
            if time <= next.time {
                let span = max(next.time - previous.time, 0.000_001)
                let share = (time - previous.time) / span
                return VideoPoint(x: previous.point.x + (next.point.x - previous.point.x) * share,
                                  y: previous.point.y + (next.point.y - previous.point.y) * share)
            }

            previous = next
        }

        return previous.point
    }
}

/// Every touch in a recording, drawn in one style.
public struct TouchOverlay: Sendable {
    public var touches: [Touch]
    public var composer: TouchComposer

    public init(touches: [Touch], style: TouchStyle = TouchStyle()) {
        self.touches = touches
        self.composer = TouchComposer(style: style)
    }

    /// What to draw at one moment in the video, in drawing order. Empty when nothing is on screen.
    public func frame(at now: Double) -> TouchFrame {
        var frame = TouchFrame()

        for touch in self.touches {
            self.composer.draw(touch: touch, at: now, into: &frame)
        }

        return frame
    }
}
