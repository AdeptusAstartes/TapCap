//
//  StyleEditorViewModel.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import AppKit
import SwiftUI

/// Backs the style editor. Picking a style loads its tuned values; each style remembers its
/// tweaks while the app is open (not saved). The style showing is the open Adept file's.
@MainActor
@Observable
final class StyleEditorViewModel {
    var style = TouchStyle.tuned(kind: .ring) {
        didSet {
            self.changed()
        }
    }

    var sampling = ColorSampling() {
        didSet {
            self.changed()
        }
    }

    /// Whether every setting is showing, not just the style, preset, color and size.
    var showsAdvanced = false

    /// Called after every edit, so the open Adept file can be saved.
    @ObservationIgnored var styleChanged: (() -> Void)?

    /// Stands for a style that's been changed from every preset.
    static let customPresetID = "custom"

    // Tweaks to the styles not showing right now, kept for this session only.
    private var tweaks: [IndicatorKind: TouchStyle] = [:]

    // Set while a file's style is being loaded, which isn't an edit.
    @ObservationIgnored private var isLoading = false

    /// Which style is showing.
    var kind: IndicatorKind {
        return self.style.indicator
    }

    /// The presets for the style showing.
    var presets: [StylePreset] {
        return TouchStyle.presets(kind: self.kind)
    }

    /// The preset the style matches (ignoring color and size), or `Self.customPresetID`.
    var presetID: String {
        get {
            return self.style.preset?.id ?? Self.customPresetID
        }
        set {
            guard let preset = self.presets.first(where: { preset in
                return preset.id == newValue
            }) else {
                return
            }

            self.style = preset.applied(color: self.style.color, size: self.style.size)
        }
    }

    /// The style's color, for a color well.
    var color: Color {
        get {
            let color = self.style.rgbColor
            return Color(red: color.red, green: color.green, blue: color.blue)
        }
        set {
            guard let rgb = NSColor(newValue).usingColorSpace(.sRGB) else {
                return
            }

            self.style.color = RGBColor(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent).hex
        }
    }

    /// Shows an Adept file's style. Tweaks to other styles are forgotten, since they belonged to
    /// the file shown before.
    func load(style: TouchStyle, sampling: ColorSampling) {
        self.isLoading = true
        self.style = style
        self.sampling = sampling
        self.tweaks = [:]
        self.isLoading = false
    }

    /// Switches styles, keeping this one's tweaks for when it's picked again.
    func select(kind: IndicatorKind) {
        if kind == self.kind {
            return
        }

        self.tweaks[self.kind] = self.style
        self.style = self.tweaks[kind] ?? TouchStyle.tuned(kind: kind)
    }

    /// Puts the current style back to its tuned values.
    func reset() {
        self.style = TouchStyle.tuned(kind: self.kind)
        self.tweaks[self.kind] = nil
    }

    private func changed() {
        if !self.isLoading {
            self.styleChanged?()
        }
    }
}
