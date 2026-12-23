//
//  Neon.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// The Neon effect: outlines, pulses, and line trails are drawn as tubes of light, white-hot
/// along their middle, that bloom out into the surrounding screen and flicker on like a neon
/// sign. Replaces the soft glow while it's on.
public struct Neon: TouchEffect {
    public var enabled: Bool = false

    /// How white-hot the middle of each line is (0 is the plain color, 1 is white).
    public var core: Double = 0.55

    /// How far the light blooms past each line, as a fraction of the touch size.
    public var bloom: Double = 0.3

    public var bloomOpacity: Double = 0.7

    /// How much the light flickers as it switches on, like a neon tube striking (0 is not at all).
    public var flicker: Double = 0.6

    /// Rings sent out one after another: a fading wake of light inside each ring as it travels out, as a fraction of the
    /// touch size (0 is none).
    public var wake: Double = 0

    public init() {
    }
}

extension Neon {
    public static let effect = Effect.neon
    public static let title = "Neon"
    public static let styles: Set<IndicatorKind> = [.ring]

    public static var settingsPath: WritableKeyPath<EffectSettings, Neon> {
        return \.neon
    }

    public static var controls: [SettingControl] {
        return [
            .slider(id: "neon.core", title: "White-hot center", \.effects.neon.core, range: 0...1),
            .slider(id: "neon.bloom", title: "Glow size", \.effects.neon.bloom, range: 0.05...0.8),
            .slider(id: "neon.bloomOpacity", title: "Glow strength", \.effects.neon.bloomOpacity, range: 0...1),
            .slider(id: "neon.flicker", title: "Flicker", \.effects.neon.flicker, range: 0...1),
            .slider(id: "neon.wake", title: "Inner glow", \.effects.neon.wake, range: 0...0.8, when: { style in
                return style.ring.motion == .echoes
            })
        ]
    }

    /// Its bloom takes the place of the soft glow.
    public var replacesGlow: Bool {
        return true
    }

    public func outlineLight(touchSize: Double) -> OutlineLight? {
        return OutlineLight(core: self.core, bloom: touchSize * self.bloom, bloomOpacity: self.bloomOpacity)
    }

    /// A neon tube striking stutters off and on for its first few frames.
    public func flicker(age: Double) -> Double {
        if self.flicker <= 0 {
            return 1
        }

        // On, off, on, dim, on: a fixed pattern in steps of about one video frame.
        let pattern: [Double] = [1, 0.1, 0.85, 0.35, 1]
        let step = Int(age / 0.033)

        if step < 0 || step >= pattern.count {
            return 1
        }

        return 1 - self.flicker * (1 - pattern[step])
    }
}
