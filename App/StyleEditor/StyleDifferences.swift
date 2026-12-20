//
//  StyleDifferences.swift
//  TapCap
//
//  Created on 12/20/26.
//

import TapCapCore

/// How the style being edited differs from the one the selected take was rendered in, for the style panel's
/// warning and the dot beside each setting that differs.
///
/// Only the highest level that differs is marked, since what's below it follows from it: a different style
/// marks Style alone (Ring's settings aren't Fire's), the same style from a different preset marks Preset
/// alone, and the same preset marks each setting changed. Color, size and which effects are on carry over when
/// the style or preset changes, so they're marked at every level.
struct StyleDifferences {
    let style: TouchStyle

    /// The selected take's style, or nil with no rendered take selected: then nothing is marked.
    let reference: TouchStyle?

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

    /// Both come from presets, and not the same one. A style whose preset isn't known (older files) is
    /// compared setting by setting instead.
    var presetDiffers: Bool {
        guard self.isDifferent, !self.styleDiffers, let mine = self.style.basePreset, let theirs = self.reference?.basePreset else {
            return false
        }

        return mine.id != theirs.id
    }

    var colorDiffers: Bool {
        return self.isDifferent && self.style.color != self.reference?.color
    }

    var sizeDiffers: Bool {
        return self.isDifferent && self.style.touchSize != self.reference?.touchSize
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

    /// Whether one of the style's own settings differs, when they're being compared one by one.
    func differs<Value: Equatable>(setting keyPath: KeyPath<TouchStyle, Value>) -> Bool {
        guard self.isDifferent, !self.styleDiffers, !self.presetDiffers, let reference = self.reference else {
            return false
        }

        return self.style[keyPath: keyPath] != reference[keyPath: keyPath]
    }
}
