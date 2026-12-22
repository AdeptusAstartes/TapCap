//
//  Glint.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// The Glint effect: a four-point star twinkles on the top right of the ring's edge, like light
/// catching glass. As the finger lands on a tap or long press, as it lifts from a swipe, and as
/// a dot opens into a ring.
public struct Glint: TouchEffect {
    public var enabled: Bool = false

    /// The star's width, as a multiple of the touch size.
    public var size: Double = 0.9

    /// Seconds it lasts.
    public var life: Double = 0.35

    /// How far it turns while it lasts, in degrees.
    public var spin: Double = 25

    public init() {
    }
}

extension Glint {
    public static let effect = Effect.glint
    public static let title = "Glint"
    public static let styles: Set<IndicatorKind> = [.ring, .disc]

    public static var settingsPath: WritableKeyPath<EffectSettings, Glint> {
        return \.glint
    }

    public static var controls: [SettingControl] {
        return [
            .number(id: "glint.size", title: "Star size", \.effects.glint.size, range: 0.2...2, unit: "×"),
            .number(id: "glint.life", title: "Duration", \.effects.glint.life, range: 0.1...1, unit: "s"),
            .number(id: "glint.spin", title: "Spin", \.effects.glint.spin, range: 0...180, unit: "°")
        ]
    }

    public func endTime(of touch: Touch, in composer: TouchComposer) -> Double? {
        return self.start(of: touch, in: composer) + self.life
    }

    // A four-point star on the top right of the indicator's edge: four long arms and four short
    // diagonal ones, each a tapering line of white-hot light. It flares up and dies away,
    // turning a little.
    public func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        let start = self.start(of: moment.touch, in: moment.composer)
        let progress = (moment.age - start) / self.life

        if progress <= 0 || progress >= 1 {
            return
        }

        let touchSize = moment.style.touchSize
        let flare = pow(sin(Double.pi * progress), 0.7)
        let edge = moment.composer.indicator.edgeRadius(moment: moment)
        let finger = moment.position(at: start)
        let center = SIMD2<Float>(Float(finger.x + edge * cos(-Double.pi / 4)), Float(finger.y + edge * sin(-Double.pi / 4)))
        let length = touchSize * self.size / 2 * flare
        let width = touchSize * 0.022 * flare
        let turn = self.spin * Double.pi / 180 * progress
        let color = Motion.whitened(color: moment.paint, by: 0.7).premultiplied(opacity: 1)

        for arm in 0..<8 {
            let long = arm % 2 == 0
            let angle = turn + Double(arm) * Double.pi / 4
            let reach = long ? length : length * 0.45
            let tip = center + SIMD2<Float>(Float(cos(angle) * reach), Float(sin(angle) * reach))
            var line = ShapeDraw(lineFrom: tip, to: center, headRadius: Float(long ? width : width * 0.7), tailRadius: Float(width * 0.12),
                                 color: color, tailOpacity: 0.15)
            line.core = 1
            line.bloom = Float(width * 5)
            line.bloomOpacity = 0.8
            frame.shapes.append(line)
        }

        var heart = ShapeDraw(center: center, outerRadius: Float(width * 7), strokeWidth: 0, fill: color, stroke: .zero)
        heart.radiant = 1
        heart.falloff = 6
        frame.shapes.append(heart)
    }

    /// Seconds into the touch when it twinkles: just after the finger lands on a tap or long
    /// press (once the indicator has popped in), and when it lifts from a swipe or
    /// a dot opens into a ring.
    private func start(of touch: Touch, in composer: TouchComposer) -> Double {
        if touch.kind == .swipe || composer.indicator.opensOnLift(style: composer.style) {
            return composer.indicator.impactTime(of: touch, in: composer)
        }

        return 0.03
    }
}
