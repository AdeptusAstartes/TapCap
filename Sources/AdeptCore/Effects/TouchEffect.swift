//
//  TouchEffect.swift
//  Adept
//
//  Created on 12/16/26.
//

/// An effect added on top of a style's preset. Each effect is one type, in its own file, that
/// holds everything about it: its settings (this type is them, saved in the Adept file), which
/// styles offer it, its controls in the editor, when it happens, how it draws, and its Metal
/// code. Every hook has a default that does nothing, so an effect implements only what it uses.
///
/// Adding an effect: write its file, add a property for it to `EffectSettings`, and a case for it
/// to `Effect` (with its type in `Effect.type`).
public protocol TouchEffect: Codable, Equatable, Sendable {
    init()

    var enabled: Bool { get set }

    static var effect: Effect { get }

    /// Where its settings live in a style's effects.
    static var settingsPath: WritableKeyPath<EffectSettings, Self> { get }

    static var title: String { get }

    /// Whether it distorts the app's pixels (see `Distortion`). Lighting effects only add light.
    static var isDistortion: Bool { get }

    /// The styles that offer it: only the ones it's been tuned to look good on.
    static var styles: Set<IndicatorKind> { get }

    /// A note after its title in the editor, like "swipes" for an effect only swipes have.
    static var note: String? { get }

    /// Whether it colors everything itself, so the style's color isn't used (Prism).
    static var replacesColor: Bool { get }

    /// Its settings in the editor's Advanced panel.
    static var controls: [SettingControl] { get }

    /// Metal code it needs, compiled with the rest of Adept's shaders.
    static var shaderSource: String { get }

    /// When it's finished with a touch, in seconds from the touch's start, if that's later than
    /// the style would be.
    func endTime(of touch: Touch, in composer: TouchComposer) -> Double?

    /// Light for the style's outlines, pulses and line trails (Neon, Plasma), if it lights them.
    func outlineLight(touchSize: Double) -> OutlineLight?

    /// How brightly the style shows this many seconds in, as it switches on (1 is fully).
    func flicker(age: Double) -> Double

    /// Whether it takes the place of the style's soft glow.
    var replacesGlow: Bool { get }

    /// A wake of light behind Sonar's rings, as a fraction of the touch size.
    var wake: Double { get }

    /// The color the style paints with, given the style's own.
    func paint(color: RGBColor) -> RGBColor

    /// Draws under the style's indicator.
    func drawBehind(moment: TouchMoment, into shapes: inout [ShapeDraw])

    /// Draws over the style's indicator: shapes, or a distortion.
    func draw(moment: TouchMoment, into frame: inout TouchFrame)

    /// Adjusts every shape the touch drew, once it's all drawn.
    func finish(shape: inout ShapeDraw)
}

/// How an effect lights outlines: how white-hot their middle is, and how far (pixels) and how
/// strongly their light blooms.
public struct OutlineLight: Equatable, Sendable {
    public var core: Double
    public var bloom: Double
    public var bloomOpacity: Double
}

extension TouchEffect {
    public static var isDistortion: Bool {
        return false
    }

    public static var note: String? {
        return nil
    }

    public static var replacesColor: Bool {
        return false
    }

    public static var shaderSource: String {
        return ""
    }

    public func endTime(of touch: Touch, in composer: TouchComposer) -> Double? {
        return nil
    }

    public func outlineLight(touchSize: Double) -> OutlineLight? {
        return nil
    }

    public func flicker(age: Double) -> Double {
        return 1
    }

    public var replacesGlow: Bool {
        return false
    }

    public var wake: Double {
        return 0
    }

    public func paint(color: RGBColor) -> RGBColor {
        return color
    }

    public func drawBehind(moment: TouchMoment, into shapes: inout [ShapeDraw]) {
    }

    public func draw(moment: TouchMoment, into frame: inout TouchFrame) {
    }

    public func finish(shape: inout ShapeDraw) {
    }

    static func isOn(in settings: EffectSettings) -> Bool {
        return settings[keyPath: self.settingsPath].enabled
    }

    /// Turns it on, with a preset's tuning for it (its defaults, with none), or off.
    static func set(on: Bool, in settings: inout EffectSettings, tuning: EffectSettings?) {
        var effect = settings[keyPath: self.settingsPath]

        if on {
            effect = tuning?[keyPath: self.settingsPath] ?? Self()
        }

        effect.enabled = on
        settings[keyPath: self.settingsPath] = effect
    }

    static func settings(in settings: EffectSettings) -> any TouchEffect {
        return settings[keyPath: self.settingsPath]
    }
}

/// An effect that distorts the app's own pixels: it redraws the footage under the touch, bent its
/// own way, so the overlay video carries a copy of the app there. Only one is on at a time.
///
/// Each one draws with its own pipeline: its Metal code (`shaderSource`) defines a vertex and a
/// fragment function named after it ("rippleVertex", "rippleFragment"), reading an array of its
/// own draw struct, which it adds to the frame with `TouchFrame.add(distortion:draw:)`.
public protocol Distortion: TouchEffect {
}

extension Distortion {
    public static var isDistortion: Bool {
        return true
    }

    static var vertexFunction: String {
        return "\(self.effect.rawValue)Vertex"
    }

    static var fragmentFunction: String {
        return "\(self.effect.rawValue)Fragment"
    }
}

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

/// Every effect's settings, as saved in an Adept file under "style.effects". Each effect's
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

    /// This style with an effect turned on or off. Turning one on loads the current preset's
    /// tuning for it (the effect's defaults, if the style is Custom). Distortions are one at a
    /// time (each redraws the app its own way), so turning one on turns the others off;
    /// lighting effects only add light, and any number can be on.
    public func turning(effect: Effect, on: Bool) -> TouchStyle {
        var style = self
        let tuning = self.preset?.effects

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
