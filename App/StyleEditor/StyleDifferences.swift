//
//  StyleDifferences.swift
//  TapCap
//
//  Created on 12/20/26.
//

import TapCapCore

/// What's been changed in the style being edited, for the reset arrow beside each setting that has been, and the Style Editor's "Different from the take" warning.
///
/// "Changed" needs something to compare with, and that depends on what's selected:
///
/// - **A rendered take is selected:** the style it was rendered in. The arrows show what would look different if it
///   were rendered again.
/// - **No take is selected:** the preset the style came from. There's always one, so a change always shows, even
///   before anything has been recorded.
/// - **The take used another style or preset:** its settings are no guide (Pop's aren't Radar's), so only Style or
///   Preset is marked as different from the take. Below that, settings are compared with the preset, as if no take
///   were selected.
///
/// Color, size and which effects are on aren't part of a preset, and carry over when the style or preset changes. So
/// they're only ever compared with a take.
struct StyleDifferences {
    let style: TouchStyle

    /// The selected take's style, or nil with no rendered take selected.
    let reference: TouchStyle?

    /// What each of the style's settings is compared with, and goes back to when it's reset: the take's style if it's
    /// from the same preset, otherwise the preset itself.
    var original: TouchStyle? {
        if let reference = self.reference, !self.styleDiffers, !self.isFromAnotherPreset {
            return reference
        }

        // Keeping the color, size and effects that are on leaves only what the preset decides to differ.
        return self.style.startingPreset?.applied(keeping: self.style)
    }

    /// Whether the take's videos look different from the style now.
    var isDifferent: Bool {
        guard let reference = self.reference else {
            return false
        }

        return !self.style.drawsLike(other: reference)
    }

    var styleDiffers: Bool {
        return self.isDifferent && self.style.indicator != self.reference?.indicator
    }

    /// Whether to mark Preset: the take used another one, or with no take, anything the preset decides has been
    /// changed. With a take from the same preset, the warning already says something has.
    var presetDiffers: Bool {
        if self.reference != nil {
            return self.isFromAnotherPreset
        }

        guard let preset = self.style.startingPreset else {
            return false
        }

        return !preset.matches(style: self.style)
    }

    var colorDiffers: Bool {
        return self.isDifferent && self.style.color != self.reference?.color
    }

    var sizeDiffers: Bool {
        return self.isDifferent && self.style.touchSize != self.reference?.touchSize
    }

    /// Whether the take and the style are the same style, from different presets. A style whose preset isn't known
    /// (older files) is compared with the take setting by setting instead.
    private var isFromAnotherPreset: Bool {
        guard self.isDifferent, !self.styleDiffers, let mine = self.style.basePreset, let theirs = self.reference?.basePreset else {
            return false
        }

        return mine.id != theirs.id
    }

    /// Whether any of these effects is on in one and off in the other.
    func differs(effects: [Effect]) -> Bool {
        guard self.isDifferent, let reference = self.reference else {
            return false
        }

        return effects.contains { effect in
            return self.style.isOn(effect: effect) != reference.isOn(effect: effect)
        }
    }

    /// Whether one of the style's own settings has been changed (see `original`).
    func differs<Value: Equatable>(setting keyPath: KeyPath<TouchStyle, Value>) -> Bool {
        guard let original = self.original else {
            return false
        }

        return self.style[keyPath: keyPath] != original[keyPath: keyPath]
    }
}
