//
//  CustomPreset.swift
//  TapCap
//
//  Created on 12/22/26.
//

import Foundation

/// A preset someone saved. The built-in ones are code (`StylePreset`); this is a file with every value of a
/// style, including the color, size, and effects that are on, which built-in presets leave alone. It's always a
/// version of a built-in preset, whose settings the editor shows for it. `PresetManager` reads and saves them.
public struct CustomPreset: Equatable, Sendable {
    public let url: URL
    public let style: TouchStyle

    /// Made once, when the preset is saved, and kept in its file. Projects remember the preset by it, so it can be
    /// renamed, or moved to another Mac, and they still know it.
    public var id: String {
        return self.style.customPresetID
    }

    /// The file's name is the preset's name, so renaming either renames both.
    public var name: String {
        return self.url.deletingPathExtension().lastPathComponent
    }

    /// How each effect is tuned when it's turned on: as it was saved, if it was on, otherwise as the built-in
    /// preset tunes it.
    public var effects: EffectSettings {
        var effects = self.style.startingPreset?.effects ?? EffectSettings()

        for effect in Effect.allCases where self.style.isOn(effect: effect) {
            effect.type.set(on: true, in: &effects, tuning: self.style.effects)
        }

        return effects
    }

    /// What a style's settings are compared with to see what's been changed: this preset, with the effects that
    /// are on in the style. An effect that's off changes nothing drawn, so its settings never count as changed.
    public func original(for current: TouchStyle) -> TouchStyle {
        var original = self.style
        original.effects = current.effects

        for effect in Effect.allCases where current.isOn(effect: effect) {
            effect.type.set(on: true, in: &original.effects, tuning: self.effects)
        }

        return original
    }

    /// Whether a style is this preset with nothing changed, its color, size, and effects included.
    public func matches(style: TouchStyle) -> Bool {
        let hasSameEffects = Effect.allCases.allSatisfy { effect in
            return self.style.isOn(effect: effect) == style.isOn(effect: effect)
        }

        return hasSameEffects && self.original(for: style).drawsLike(other: style)
    }
}
