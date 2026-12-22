//
//  Charge.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// The Charge effect, for taps and long presses: light fills the touch and motes are drawn in
/// while the finger is down, then it flashes out as it lifts. A tap charges fully in its brief
/// hold; a long press over `fullAfter`, so it flashes brighter the longer it was held.
public struct Charge: TouchEffect {
    public var enabled: Bool = false

    /// Seconds of holding a long press to charge fully.
    public var fullAfter: Double = 1

    /// How big the flash gets, as a multiple of the touch size, and how long it lasts.
    public var flash: Double = 1.6
    public var flashLength: Double = 0.3

    /// Motes of light drawn in while charging.
    public var motes: Int = 8

    public init() {
    }
}

extension Charge {
    public static let effect = Effect.charge
    public static let title = "Charge"
    public static let styles: Set<IndicatorKind> = [.ring, .disc]

    /// A swipe moves the moment it lands, so there's nothing to gather around.
    public static let note: String? = "taps and long presses only"

    public static var settingsPath: WritableKeyPath<EffectSettings, Charge> {
        return \.charge
    }

    public static var controls: [SettingControl] {
        return [
            .slider(id: "charge.fullAfter", title: "Full charge time", \.effects.charge.fullAfter, range: 0.2...3, unit: "s"),
            .slider(id: "charge.flash", title: "Flash size", \.effects.charge.flash, range: 1...3, unit: "×"),
            .slider(id: "charge.flashLength", title: "Flash duration", \.effects.charge.flashLength, range: 0.1...1, unit: "s"),
            .stepper(id: "charge.motes", title: "Specks of light", \.effects.charge.motes, range: 0...24)
        ]
    }

    public func endTime(of touch: Touch, in composer: TouchComposer) -> Double? {
        if touch.kind == .swipe {
            return nil
        }

        return composer.liftTime(of: touch) + self.flashLength
    }

    // While the finger is down: light fills the touch from the middle out, and motes of light
    // spiral in from outside, faster and brighter as it charges.
    public func drawBehind(moment: TouchMoment, into shapes: inout [ShapeDraw]) {
        if moment.touch.kind == .swipe || moment.age >= moment.lift {
            return
        }

        let touchSize = moment.style.touchSize
        let level = self.level(moment: moment, age: moment.age)
        let center = Motion.simdPoint(from: moment.here)
        var light = ShapeDraw(center: center, outerRadius: Float(touchSize / 2 * (0.2 + 0.8 * level)), strokeWidth: 0,
                              fill: moment.paint.premultiplied(opacity: 0.35 + 0.55 * level), stroke: .zero)
        light.radiant = Float(0.3 + 0.7 * level)
        light.falloff = 2
        shapes.append(light)

        let motes = max(self.motes, 0)
        let period = 0.55 - 0.25 * level

        for mote in 0..<motes {
            let phase = (moment.age / period + Double(mote) / Double(max(motes, 1))).truncatingRemainder(dividingBy: 1)
            let angle = 2 * Double.pi * Motion.random(seed: moment.touch.start, index: mote, salt: 20) + phase * 1.2
            let distance = touchSize * (0.95 - 0.45 * phase)
            let radius = touchSize * 0.018 * (0.6 + 0.4 * level)
            let spot = center + SIMD2<Float>(Float(cos(angle) * distance), Float(sin(angle) * distance))
            var dot = ShapeDraw(center: spot, outerRadius: Float(radius), strokeWidth: 0,
                                fill: moment.paint.premultiplied(opacity: sin(Double.pi * phase) * (0.4 + 0.6 * level)), stroke: .zero)
            dot.core = 1
            dot.bloom = Float(radius * 4)
            dot.bloomOpacity = 0.7
            shapes.append(dot)
        }
    }

    // As the finger lifts: the gathered light flashes out in a burst of light and a ring,
    // brighter the more it charged.
    public func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        let progress = (moment.age - moment.lift) / max(self.flashLength, 0.05)

        if moment.touch.kind == .swipe || progress < 0 || progress >= 1 {
            return
        }

        let touchSize = moment.style.touchSize
        let level = self.level(moment: moment, age: moment.lift)
        let center = Motion.simdPoint(from: moment.here)
        let radius = touchSize / 2 * (1 + (self.flash - 1) * Motion.easeOut(value: progress))
        let strength = level * (1 - progress)
        var light = ShapeDraw(center: center, outerRadius: Float(radius), strokeWidth: 0,
                              fill: moment.paint.premultiplied(opacity: 0.9 * strength * (1 - progress)), stroke: .zero)
        light.radiant = 1
        light.falloff = 2.5
        frame.shapes.append(light)

        var ring = ShapeDraw(center: center, outerRadius: Float(radius), strokeWidth: Float(touchSize * 0.03 * (1 - progress) + 1),
                             fill: .zero, stroke: moment.paint.premultiplied(opacity: strength))
        ring.core = 0.8
        ring.bloom = Float(touchSize * 0.25)
        ring.bloomOpacity = 0.7
        frame.shapes.append(ring)
    }

    /// How charged the touch is, 0 to 1, this many seconds in. A tap charges fully in its brief
    /// hold; a long press over `fullAfter`, so a longer press flashes brighter.
    private func level(moment: TouchMoment, age: Double) -> Double {
        let full = moment.touch.kind == .tap ? moment.lift : self.fullAfter
        return Motion.clamp(value: age / max(full, 0.05))
    }
}
