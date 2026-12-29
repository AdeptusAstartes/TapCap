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
/// - **A preview has been run since:** the same take's style, or if none was selected, the style there was when
///   previewing began (`StyleEditorViewModel.previewBegan`). It counts as the take's here.
/// - **No take is selected:** the preset the style came from: the person's own (`CustomPreset`) or a built-in one.
///   There's always one, so a change always shows, even before anything has been recorded.
/// - **The take used another style or preset:** its settings are no guide (Pop's aren't Radar's), so only Style or
///   Preset is marked as different from the take. Below that, settings are compared with the preset, as if no take
///   were selected.
///
/// Color, size, and which effects are on aren't part of a built-in preset, and carry over when the style or preset
/// changes. So they're compared with the take, or with none, the person's own preset, which does have them.
struct StyleDifferences {
    let style: TouchStyle

    /// The selected take's style, or the one held while previewing; nil with neither.
    let reference: TouchStyle?

    /// The person's own preset the style came from, or nil if it came from a built-in one.
    var customPreset: CustomPreset? = nil

    /// What each of the style's settings is compared with, and goes back to when it's reset: the take's style if it's
    /// from the same preset, otherwise the preset itself.
    var original: TouchStyle? {
        if let reference = self.reference, !self.styleDiffers, !self.isFromAnotherPreset {
            return reference
        }

        if let customPreset = self.customPreset {
            return customPreset.original(for: self.style)
        }

        // Keeping the color, size, and effects that are on leaves only what the preset decides to differ.
        return self.style.startingPreset?.applied(keeping: self.style)
    }

    /// What color, size, and which effects are on are compared with, or nil if nothing decides them.
    var originalExtras: TouchStyle? {
        return self.reference ?? self.customPreset?.style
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

        if let customPreset = self.customPreset {
            return !customPreset.matches(style: self.style)
        }

        guard let preset = self.style.startingPreset else {
            return false
        }

        return !preset.matches(style: self.style)
    }

    var colorDiffers: Bool {
        guard let original = self.originalExtras else {
            return false
        }

        return self.style.color != original.color
    }

    var sizeDiffers: Bool {
        guard let original = self.originalExtras else {
            return false
        }

        return self.style.touchSize != original.touchSize
    }

    /// Whether the take and the style are the same style, from different presets. A style whose preset isn't known
    /// (older files) is compared with the take setting by setting instead.
    private var isFromAnotherPreset: Bool {
        guard self.isDifferent, !self.styleDiffers, let reference = self.reference else {
            return false
        }

        if self.style.customPresetID != reference.customPresetID {
            return true
        }

        guard let mine = self.style.basePreset, let theirs = reference.basePreset else {
            return false
        }

        return mine.id != theirs.id
    }

    /// Whether any of these effects is on in one and off in the other.
    func differs(effects: [Effect]) -> Bool {
        guard let original = self.originalExtras else {
            return false
        }

        return effects.contains { effect in
            return self.style.isOn(effect: effect) != original.isOn(effect: effect)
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
