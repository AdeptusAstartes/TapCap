//
//  TouchEffect.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// An effect added on top of a style's preset. Each effect is one type, in its own file, that
/// holds everything about it: its settings (this type is them, saved in the TapCap file), which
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

    /// Metal code it needs, compiled with the rest of TapCap's shaders.
    static var shaderSource: String { get }

    /// When it's finished with a touch, in seconds from the touch's start, if that's later than
    /// the style would be.
    func endTime(of touch: Touch, in composer: TouchComposer) -> Double?

    /// Light for the style's outlines, pulses, and line trails (Neon, Plasma), if it lights them.
    func outlineLight(touchSize: Double) -> OutlineLight?

    /// How brightly the style shows this many seconds in, as it switches on (1 is fully).
    func flicker(age: Double) -> Double

    /// Whether it takes the place of the style's soft glow.
    var replacesGlow: Bool { get }

    /// A wake of light behind rings sent out one after another, as a fraction of the touch size.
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
