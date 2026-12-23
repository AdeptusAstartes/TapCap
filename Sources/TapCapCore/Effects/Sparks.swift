//
//  Sparks.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// The Sparks effect: sparks thrown out from the touch that slow down, drop a little, and fade.
/// From a tap or long press as the finger lands; from a dot (Ring's Pop, say) as it opens.
public struct Sparks: TouchEffect {
    public var enabled: Bool = false
    public var count: Int = 14

    /// How far they fly, as a multiple of the touch size.
    public var reach: Double = 1.1

    /// Seconds each lives.
    public var life: Double = 0.5

    /// Thickness, as a fraction of the touch size.
    public var size: Double = 0.035

    public init() {
    }
}

extension Sparks {
    public static let effect = Effect.sparks
    public static let title = "Sparks"
    public static let styles: Set<IndicatorKind> = [.ring]

    public static var settingsPath: WritableKeyPath<EffectSettings, Sparks> {
        return \.sparks
    }

    public static var controls: [SettingControl] {
        return [
            .stepper(id: "sparks.count", title: "Number of sparks", \.effects.sparks.count, range: 1...40),
            .slider(id: "sparks.reach", title: "Distance", \.effects.sparks.reach, range: 0.2...3, unit: "×"),
            .slider(id: "sparks.life", title: "Duration", \.effects.sparks.life, range: 0.1...1.5, unit: "s"),
            .slider(id: "sparks.size", title: "Spark thickness", \.effects.sparks.size, range: 0.01...0.1)
        ]
    }

    public func endTime(of touch: Touch, in composer: TouchComposer) -> Double? {
        var end: Double?

        if let start = self.burstStart(of: touch, in: composer) {
            end = start + self.life
        }

        if touch.kind == .swipe {
            end = max(end ?? 0, composer.travelTime(of: touch) + self.life)
        }

        return end
    }

    public func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        if let start = self.burstStart(of: moment.touch, in: moment.composer) {
            self.drawBurst(moment: moment, start: start, into: &frame.shapes)
        }

        if moment.touch.kind == .swipe {
            self.drawStream(moment: moment, into: &frame.shapes)
        }
    }

    /// Seconds into the touch when its sparks fly in one burst, or nil if they don't: as the
    /// finger lands on a tap or long press, and as a dot opens into a ring. A swipe moves the moment
    /// it lands, so a burst there would be left behind unseen: it streams them instead.
    private func burstStart(of touch: Touch, in composer: TouchComposer) -> Double? {
        if touch.kind == .swipe && !composer.indicator.opensOnLift(style: composer.style) {
            return nil
        }

        return composer.indicator.impactTime(of: touch, in: composer)
    }

    // A burst of streaks flying out from the edge of the touch, each its own direction, speed
    // and life (fixed per touch, so a frame always draws the same).
    private func drawBurst(moment: TouchMoment, start: Double, into shapes: inout [ShapeDraw]) {
        let touch = moment.touch
        let center = touch.kind == .tap ? touch.to : moment.position(at: start)
        let count = max(self.count, 1)

        for index in 0..<count {
            let life = self.life * (0.6 + 0.4 * Motion.random(seed: touch.start, index: index, salt: 1))
            let angle = 2 * Double.pi * (Double(index) + 0.8 * Motion.random(seed: touch.start, index: index, salt: 2)) / Double(count)
            let speed = 0.55 + 0.45 * Motion.random(seed: touch.start, index: index, salt: 3)
            self.drawSpark(moment: moment, center: center, angle: angle, speed: speed, progress: (moment.age - start) / life, into: &shapes)
        }
    }

    // Sparks thrown off the finger the whole time it moves, backward against its travel and
    // fanned out, like a grinder on metal. They come from fixed moments along the swipe (about
    // four times `count` a second), so each keeps its path from frame to frame.
    private func drawStream(moment: TouchMoment, into shapes: inout [ShapeDraw]) {
        let touch = moment.touch
        let spacing = 1 / (Double(max(self.count, 1)) * 4)
        let travel = moment.composer.travelTime(of: touch)
        let first = max(0, Int((moment.age - self.life) / spacing))
        let last = Int(min(moment.age, travel) / spacing)

        if last < first {
            return
        }

        for slot in first...last {
            let thrown = Double(slot) * spacing
            let life = self.life * (0.5 + 0.5 * Motion.random(seed: touch.start, index: slot, salt: 1))
            let progress = (moment.age - thrown) / life

            if progress <= 0 || progress >= 1 {
                continue
            }

            // Backward: the way the finger came from, give or take 50°.
            let here = moment.position(at: thrown)
            let before = moment.position(at: max(thrown - 0.03, 0))
            let after = moment.position(at: thrown + 0.03)
            let back = atan2(before.y - after.y, before.x - after.x)
            let fan = (Motion.random(seed: touch.start, index: slot, salt: 2) - 0.5) * 1.75
            let speed = 0.4 + 0.6 * Motion.random(seed: touch.start, index: slot, salt: 3)
            self.drawSpark(moment: moment, center: here, angle: back + fan, speed: speed, progress: progress, into: &shapes)
        }
    }

    // One spark: a short streak that slows down, drops a little, and fades, white-hot at first
    // and cooling to the style's color.
    private func drawSpark(moment: TouchMoment, center: VideoPoint, angle: Double, speed: Double, progress: Double, into shapes: inout [ShapeDraw]) {
        if progress <= 0 || progress >= 1 {
            return
        }

        let touchSize = moment.style.touchSize
        let head = self.point(touchSize: touchSize, center: center, angle: angle, speed: speed, progress: progress)
        let tail = self.point(touchSize: touchSize, center: center, angle: angle, speed: speed, progress: max(progress - 0.12, 0))
        let width = touchSize * self.size / 2 * (1 - progress * 0.5)
        let color = Motion.whitened(color: moment.paint, by: (1 - progress) * 0.7)
        var streak = ShapeDraw(lineFrom: tail, to: head, headRadius: Float(width), tailRadius: Float(width * 0.3),
                               color: color.premultiplied(opacity: 1 - progress * progress), tailOpacity: 0.2)
        streak.core = 0.8
        streak.bloom = Float(width * 4)
        streak.bloomOpacity = 0.7
        shapes.append(streak)
    }

    private func point(touchSize: Double, center: VideoPoint, angle: Double, speed: Double, progress: Double) -> SIMD2<Float> {
        let distance = touchSize * (0.3 + self.reach * speed * Motion.easeOut(value: progress))
        let drop = touchSize * 0.25 * progress * progress
        return SIMD2<Float>(Float(center.x + cos(angle) * distance), Float(center.y + sin(angle) * distance + drop))
    }
}
