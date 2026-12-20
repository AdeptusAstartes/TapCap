//
//  Indicator.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// A style: the shape drawn for a touch and how it moves. Each style is one type, in its own
/// file, holding everything about it: its tuned values and presets, its controls in the editor,
/// and how it draws. A style's own settings (if it has any) are a type in the same file, saved
/// in the TapCap file under the style's name.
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

/// Every style, as saved in the TapCap file.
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
