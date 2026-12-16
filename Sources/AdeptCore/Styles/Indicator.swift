//
//  Indicator.swift
//  Adept
//
//  Created on 12/16/26.
//

/// A style: the shape drawn for a touch and how it moves. Each style is one type, in its own
/// file, holding everything about it: its tuned values and presets, its controls in the editor,
/// and how it draws. A style's own settings (if it has any) are a type in the same file, saved
/// in the Adept file under the style's name.
///
/// Adding a style: write its file, add a case for it to `IndicatorKind` (with its type in
/// `IndicatorKind.indicator`), and a property for its settings to `TouchStyle` if it has any.
public protocol Indicator {
    static var kind: IndicatorKind { get }

    static var title: String { get }

    /// The style's own look: picking the style loads these values. Its first preset.
    static var tuned: TouchStyle { get }

    static var presets: [StylePreset] { get }

    /// The style's own settings in the editor's Advanced panel.
    static var controls: [SettingControl] { get }

    /// Whether the trail, pulse, glow and effects every style shares are drawn (Fire draws all
    /// of itself).
    static var drawsSharedParts: Bool { get }

    /// Whether the soft glow is drawn behind it.
    static var hasGlow: Bool { get }

    /// Whether it's drawn in the style's color (Fire burns in its own).
    static var usesColor: Bool { get }

    /// Whether it holds until the finger lifts and then bursts (Ring Burst), so effects that
    /// happen once happen then, even on a swipe.
    static var burstsOnLift: Bool { get }

    /// When it's finished drawing a touch, in seconds from the touch's start. `standard` is when
    /// the shared parts finish: the fade after the lift, or the pulse.
    static func endTime(of touch: Touch, standard: Double, in composer: TouchComposer) -> Double

    /// Seconds into the touch when effects that happen once (a ripple, a shockwave, a glint)
    /// happen: as the finger lands on a tap or long press, and as it lifts from a swipe, which
    /// moves the moment it lands.
    static func impactTime(of touch: Touch, in composer: TouchComposer) -> Double

    /// How far the indicator's edge is from the finger right now, in pixels (where Glint twinkles).
    static func edgeRadius(moment: TouchMoment) -> Double

    static func draw(moment: TouchMoment, into frame: inout TouchFrame)
}

extension Indicator {
    public static var controls: [SettingControl] {
        return []
    }

    public static var drawsSharedParts: Bool {
        return true
    }

    public static var hasGlow: Bool {
        return true
    }

    public static var usesColor: Bool {
        return true
    }

    public static var burstsOnLift: Bool {
        return false
    }

    public static func endTime(of touch: Touch, standard: Double, in composer: TouchComposer) -> Double {
        return standard
    }

    public static func impactTime(of touch: Touch, in composer: TouchComposer) -> Double {
        return touch.kind == .swipe ? composer.travelTime(of: touch) : 0
    }

    public static func edgeRadius(moment: TouchMoment) -> Double {
        return moment.style.touchSize * moment.scale / 2
    }
}

/// Every style, as saved in the Adept file.
public enum IndicatorKind: String, CaseIterable, Codable, Sendable {
    case ring
    case halo
    case sonar
    case ringBurst
    case fire

    /// The type that is the style.
    public var indicator: any Indicator.Type {
        switch self {
        case .ring:
            return Ring.self

        case .halo:
            return Halo.self

        case .sonar:
            return Sonar.self

        case .ringBurst:
            return RingBurst.self

        case .fire:
            return Fire.self
        }
    }

    public var title: String {
        return self.indicator.title
    }
}

/// A named look within a style: every setting except color, size and effects, which stay as the
/// person set them when a preset is picked. A preset also tunes each effect for its look, used
/// when that effect is on.
public struct StylePreset: Equatable, Identifiable, Sendable {
    public var name: String
    public var style: TouchStyle

    /// Each effect, tuned for this preset (whether each is on is ignored).
    public var effects: EffectSettings

    public var id: String {
        return "\(self.style.indicator.rawValue).\(self.name)"
    }

    public init(name: String, style: TouchStyle, effects: EffectSettings = EffectSettings()) {
        self.name = name
        self.style = style
        self.effects = effects
    }

    /// The preset's look, keeping another style's color, size and effects. Effects that are on
    /// get this preset's tuning.
    public func applied(keeping current: TouchStyle) -> TouchStyle {
        var style = self.style
        style.color = current.color
        style.touchSize = current.touchSize

        for effect in Effect.allCases {
            effect.type.set(on: current.isOn(effect: effect), in: &style.effects, tuning: self.effects)
        }

        return style
    }

    /// This preset's look with an effect turned on (with this preset's tuning for it) or off.
    public func tuned(effect: Effect, on: Bool) -> TouchStyle {
        var style = self.style
        effect.type.set(on: on && effect.type.styles.contains(style.indicator), in: &style.effects, tuning: self.effects)
        return style
    }

    /// Whether a style is this preset, whatever its color, size and effects.
    public func matches(style: TouchStyle) -> Bool {
        var preset = self.applied(keeping: style)
        preset.effects = style.effects
        return preset == style
    }
}

extension TouchStyle {

    /// A style's own look, which picking the style loads.
    public static func tuned(kind: IndicatorKind) -> TouchStyle {
        return kind.indicator.tuned
    }

    /// A style's presets. The first is the style's own look (`tuned(kind:)`).
    public static func presets(kind: IndicatorKind) -> [StylePreset] {
        return kind.indicator.presets
    }

    /// The preset this style is (ignoring color, size and effects), or nil if it's been customized.
    public var preset: StylePreset? {
        return Self.presets(kind: self.indicator).first { preset in
            return preset.matches(style: self)
        }
    }
}
