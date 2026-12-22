//
//  Effect.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// Every effect, in the order they're listed in the editor and drawn.
public enum Effect: String, CaseIterable, Codable, Sendable {
    case neon
    case plasma
    case radiant
    case prism
    case sparks
    case charge
    case glint
    case ripple
    case glass
    case dent
    case shockwave
    case smear
    case glitch

    /// The type that is the effect.
    public var type: any TouchEffect.Type {
        switch self {
        case .neon:
            return Neon.self

        case .plasma:
            return Plasma.self

        case .radiant:
            return Radiant.self

        case .prism:
            return Prism.self

        case .sparks:
            return Sparks.self

        case .charge:
            return Charge.self

        case .glint:
            return Glint.self

        case .ripple:
            return WaterRipple.self

        case .glass:
            return Glass.self

        case .dent:
            return Dent.self

        case .shockwave:
            return Shockwave.self

        case .smear:
            return Smear.self

        case .glitch:
            return Glitch.self
        }
    }

    public var title: String {
        return self.type.title
    }

    public var isDistortion: Bool {
        return self.type.isDistortion
    }

    /// The effects a style offers, in order.
    public static func offered(by kind: IndicatorKind) -> [Effect] {
        return self.allCases.filter { effect in
            return effect.type.styles.contains(kind)
        }
    }
}

/// Every effect's settings, as saved in a TapCap file under "style.effects". Each effect's
/// settings are kept whether it's on or not, so turning one off and on again keeps its tweaks.
public struct EffectSettings: Equatable, Codable, Sendable {
    public var neon = Neon()
    public var plasma = Plasma()
    public var radiant = Radiant()
    public var prism = Prism()
    public var sparks = Sparks()
    public var charge = Charge()
    public var glint = Glint()
    public var ripple = WaterRipple()
    public var glass = Glass()
    public var dent = Dent()
    public var shockwave = Shockwave()
    public var smear = Smear()
    public var glitch = Glitch()

    public init() {
    }
}

extension TouchStyle {

    /// Whether an effect is on. Effects this style doesn't offer are never on.
    public func isOn(effect: Effect) -> Bool {
        return effect.type.styles.contains(self.indicator) && effect.type.isOn(in: self.effects)
    }

    /// The effects that are on, in drawing order.
    public var activeEffects: [any TouchEffect] {
        return Effect.allCases.filter { effect in
            return self.isOn(effect: effect)
        }.map { effect in
            return effect.type.settings(in: self.effects)
        }
    }

    /// The distortion that's on, if any.
    public var distortion: Effect? {
        return Effect.allCases.first { effect in
            return effect.isDistortion && self.isOn(effect: effect)
        }
    }

    /// Whether a distortion is on.
    public var hasDistortion: Bool {
        return self.distortion != nil
    }

    /// Whether the style's color is used: not by Fire, which burns in its own colors, or with an
    /// effect that colors everything itself.
    public var usesColor: Bool {
        let replaced = Effect.allCases.contains { effect in
            return effect.type.replacesColor && self.isOn(effect: effect)
        }

        return self.indicator.indicator.usesColor && !replaced
    }

    /// This style with an effect turned on or off. Turning one on loads the tuning for it
    /// of the preset the style came from, even if its settings have been changed. Distortions are one at a
    /// time (each redraws the app its own way), so turning one on turns the others off;
    /// lighting effects only add light, and any number can be on.
    ///
    /// - Parameter tuning: used instead of the built-in preset's, for a style from a `CustomPreset`.
    public func turning(effect: Effect, on: Bool, tuning: EffectSettings? = nil) -> TouchStyle {
        var style = self
        let tuning = tuning ?? self.startingPreset?.effects

        if self.isOn(effect: effect) != on {
            effect.type.set(on: on && effect.type.styles.contains(self.indicator), in: &style.effects, tuning: tuning)
        }

        if on && effect.isDistortion {
            for other in Effect.allCases where other.isDistortion && other != effect {
                other.type.set(on: false, in: &style.effects, tuning: tuning)
            }
        }

        return style
    }
}
