//
//  StylePreset.swift
//  TapCap
//
//  Created on 12/17/26.
//

import Foundation

/// A named look within a style: every setting except color, size, and effects, which stay as the
/// person set them when a preset is picked. A preset also tunes each effect for its look, used
/// when that effect is on. Each preset is one type, in its own file beside its style's, and named after both (`RingPopPreset`).
public protocol StylePreset: Sendable {
    var name: String { get }
    var style: TouchStyle { get }

    /// Every setting the Advanced panel shows for it, in order. Only what's listed is shown.
    var settings: [SettingSection] { get }

    /// Each effect, tuned for this preset (whether each is on is ignored).
    var effects: EffectSettings { get }
}

extension StylePreset {
    public var id: String {
        return "\(self.style.indicator.rawValue).\(self.name)"
    }

    public var effects: EffectSettings {
        return EffectSettings()
    }

    /// The preset's look, keeping another style's color, size, and effects. Effects that are on
    /// get this preset's tuning.
    public func applied(keeping current: TouchStyle) -> TouchStyle {
        var style = self.style
        style.presetName = self.name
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

    /// Whether a style is this preset, whatever its color, size, and effects.
    public func matches(style: TouchStyle) -> Bool {
        var preset = self.applied(keeping: style)
        preset.effects = style.effects
        return preset.drawsLike(other: style)
    }
}

/// Presets listed together in the editor's menu, under a title if they have one.
public struct StylePresetGroup: Sendable {
    public var title: String?
    public var presets: [any StylePreset]
}

extension TouchStyle {

    /// A style's own look, which picking the style loads.
    public static func tuned(kind: IndicatorKind) -> TouchStyle {
        return kind.indicator.tuned
    }

    /// A style's presets. One is the style's own look (`tuned(kind:)`).
    public static func presets(kind: IndicatorKind) -> [any StylePreset] {
        return kind.indicator.presets
    }

    /// The preset this style is (ignoring color, size, and effects), or nil if it's been customized.
    public var preset: (any StylePreset)? {
        return Self.presets(kind: self.indicator).first { preset in
            return preset.matches(style: self)
        }
    }

    /// The preset the style comes from: the one last picked, even if its settings have been changed since, or
    /// for a style saved before that was kept, the one it matches. Nil if neither is known.
    public var basePreset: (any StylePreset)? {
        let picked = Self.presets(kind: self.indicator).first { preset in
            return preset.name == self.presetName
        }

        return picked ?? self.preset
    }

    /// The preset to treat the style as a version of: `basePreset`, or when that isn't known, its kind's own look.
    public var startingPreset: (any StylePreset)? {
        return self.basePreset ?? Self.tuned(kind: self.indicator).preset
    }

    /// The settings the Advanced panel shows: those of the preset the style is a version of.
    public var settings: [SettingSection] {
        return self.startingPreset?.settings ?? []
    }
}
