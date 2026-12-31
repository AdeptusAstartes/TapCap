//
//  StyleEditorViewModel.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import AppKit

/// Backs the style editor. Picking a style loads its tuned values; each style remembers its
/// tweaks while the app is open (not saved). The style showing is the open TapCap file's.
@MainActor
@Observable
final class StyleEditorViewModel {
    var style = TouchStyle.tuned(kind: .ring) {
        didSet {
            self.changed()
        }
    }

    /// The presets the person has saved, for every style (see `StyleEditorViewModel+Presets`).
    var customPresets: [CustomPreset] = []

    /// Why a preset couldn't be saved or read, shown in an alert.
    var errorMessage: String?

    /// Whether every setting is showing, not just the style, preset, color, and size.
    var showsAdvanced = false

    /// Called after every edit, so the open TapCap file can be saved.
    @ObservationIgnored var styleChanged: (() -> Void)?

    /// The style the selected take was rendered in, or nil. Set by the app; what it reads is observed, so the
    /// panel follows the take selected.
    @ObservationIgnored var takeStyle: () -> TouchStyle? = {
        return nil
    }

    /// Whether a take is being recorded or rendered, which locks the style: the take keeps the one it started with.
    /// Set by the app, and observed like `takeStyle`.
    @ObservationIgnored var isLocked: () -> Bool = {
        return false
    }

    /// The style changes are compared with once a preview has started, or nil (see `previewBegan`).
    private(set) var heldStyle: HeldStyle?

    /// One-click colors: pure, full-strength colors, plus white and black.
    static let swatches: [(name: String, hex: String)] = [
        ("White", "#FFFFFF"),
        ("Black", "#000000"),
        ("Red", "#FF0000"),
        ("Orange", "#FF8000"),
        ("Yellow", "#FFFF00"),
        ("Green", "#00FF00"),
        ("Cyan", "#00FFFF"),
        ("Blue", "#0000FF"),
        ("Magenta", "#FF00FF")
    ]

    @ObservationIgnored let presetManager: PresetManager
    @ObservationIgnored let finderManager = FinderManager()

    // Tweaks to the styles not showing right now, kept for this session only.
    private var tweaks: [IndicatorKind: TouchStyle] = [:]

    // Set while a file's style is being loaded, which isn't an edit.
    @ObservationIgnored private var isLoading = false

    /// Which style is showing.
    var kind: IndicatorKind {
        return self.style.indicator
    }

    /// The presets for the style showing.
    var presets: [any StylePreset] {
        return TouchStyle.presets(kind: self.kind)
    }

    /// The same presets, as the menu groups them.
    var presetGroups: [StylePresetGroup] {
        return self.kind.indicator.presetGroups
    }

    /// What's been changed in the style, since the selected take, since previewing began, or with neither, the preset.
    var differences: StyleDifferences {
        return StyleDifferences(style: self.style, reference: self.reference, customPreset: self.customPreset)
    }

    /// Whether changes are compared with a take, not with the style there was when previewing began.
    var isComparedWithTake: Bool {
        return self.takeStyle() != nil || self.heldStyle?.isTakes == true
    }

    /// The whole style that changes are compared with, and Reset Style goes back to; nil if there's only the preset.
    private var reference: TouchStyle? {
        return self.takeStyle() ?? self.heldStyle?.style
    }

    init(presetManager: PresetManager = PresetManager()) {
        self.presetManager = presetManager
        self.customPresets = presetManager.presets()
    }

    /// A picture of a style, for its tile, to suit dark mode or light.
    func picture(kind: IndicatorKind, isDark: Bool) -> CGImage? {
        return RenderManager.shared.picture(kind: kind, isDark: isDark)
    }

    // MARK: - Previewing
    /// A preview is starting, which deselects the take. Changes are still compared with that take, or with none, with
    /// the style as it is now. Another preview changes nothing: trying a style out isn't deciding on it, so what's
    /// been changed stays marked until a take is recorded or selected.
    func previewBegan() {
        if let take = self.takeStyle() {
            self.heldStyle = HeldStyle(style: take, isTakes: true)
        } else if self.heldStyle == nil {
            self.heldStyle = HeldStyle(style: self.style, isTakes: false)
        }
    }

    /// A take was selected, or another project opened, so what was being previewed is no longer the comparison.
    func forgetHeldStyle() {
        self.heldStyle = nil
    }

    // MARK: - Undoing changes
    /// Puts every setting back to the style they're compared with.
    func resetStyle() {
        if let reference = self.reference {
            self.style = reference
        }
    }

    /// Puts what the preset decides back to the take's or, with no take, the preset's. That's everything for the
    /// person's own preset; a built-in one leaves color, size, and which effects are on.
    func resetPreset() {
        if self.reference == nil, let customPreset = self.customPreset {
            self.style = customPreset.style
            return
        }

        guard var original = self.reference ?? self.style.startingPreset?.applied(keeping: self.style) else {
            return
        }

        original.color = self.style.color
        original.touchSize = self.style.touchSize
        original.effects = self.style.effects
        self.style = original
    }

    /// Puts one of the style's settings back to what it's compared with (see `StyleDifferences.original`).
    func reset<Value>(setting keyPath: WritableKeyPath<TouchStyle, Value>) {
        if let original = self.differences.original {
            self.style[keyPath: keyPath] = original[keyPath: keyPath]
        }
    }

    /// Puts the color or size back to what it's compared with (see `StyleDifferences.originalExtras`).
    func reset<Value>(extra keyPath: WritableKeyPath<TouchStyle, Value>) {
        if let original = self.differences.originalExtras {
            self.style[keyPath: keyPath] = original[keyPath: keyPath]
        }
    }

    /// Turns these effects on or off as they are in what they're compared with.
    func reset(effects: [Effect]) {
        guard let original = self.differences.originalExtras else {
            return
        }

        var style = self.style

        // Off first, since only one distortion can be on.
        for effect in effects where style.isOn(effect: effect) && !original.isOn(effect: effect) {
            style = style.turning(effect: effect, on: false, tuning: self.customPreset?.effects)
        }

        for effect in effects where !style.isOn(effect: effect) && original.isOn(effect: effect) {
            style = style.turning(effect: effect, on: true, tuning: self.customPreset?.effects)
        }

        self.style = style
    }

    /// The preset the style is a version of, which stays the same however much its settings are changed. Picking one
    /// loads it.
    var presetID: String? {
        get {
            return self.customPreset?.id ?? self.style.startingPreset?.id
        }
        set {
            let customPreset = self.shownCustomPresets.first { preset in
                return preset.id == newValue
            }

            if let customPreset {
                self.style = customPreset.style
                return
            }

            guard let preset = self.presets.first(where: { preset in
                return preset.id == newValue
            }) else {
                return
            }

            self.style = preset.applied(keeping: self.style)
        }
    }

    /// The effects the style showing offers.
    var effects: [Effect] {
        return Effect.offered(by: self.kind)
    }

    /// The effects that are on, whose settings show in Advanced.
    var effectsOn: [Effect] {
        return self.effects.filter { effect in
            return self.isOn(effect: effect)
        }
    }

    /// The preset's settings, as it lists them, leaving out those that do nothing right now (Bounce with Spring off).
    var settings: [SettingSection] {
        return self.style.settings.map { section in
            var shown = section
            shown.controls = section.controls.filter { control in
                return control.applies(to: self.style)
            }

            return shown
        }
    }

    /// An effect's settings for the style showing.
    func controls(effect: Effect) -> [SettingControl] {
        return effect.type.controls.filter { control in
            return control.applies(to: self.style)
        }
    }

    /// An effect's name in the effect drop-downs, with its note if it has one: "Neon",
    /// "Smear (swipes and drags only)".
    func menuTitle(effect: Effect) -> String {
        guard let note = effect.type.note else {
            return effect.localizedTitle
        }

        return String(localized: .styleEffectWithNote(effect: effect.localizedTitle, note: String(localized: .core(name: note))))
    }

    /// An effect's section title in Advanced: "Neon Effect", "Smear Effect (swipes and drags only)".
    func settingsTitle(effect: Effect) -> String {
        guard let note = effect.type.note else {
            return String(localized: .styleEffectSettings(effect: effect.localizedTitle))
        }

        return String(localized: .styleEffectSettingsWithNote(effect: effect.localizedTitle, note: String(localized: .core(name: note))))
    }

    /// The style's lighting effects (any number can be on) and distortion effects (one at a time).
    var lightingEffects: [Effect] {
        return self.effects.filter { effect in
            return !effect.isDistortion
        }
    }

    var distortionEffects: [Effect] {
        return self.effects.filter { effect in
            return effect.isDistortion
        }
    }

    /// The lighting effects that are on, for their drop-down's title: "None", "Neon", "Neon, Sparks".
    var lightingSummary: String {
        let on = self.lightingEffects.filter { effect in
            return self.isOn(effect: effect)
        }

        if on.isEmpty {
            return String(localized: .styleEffectsNone)
        }

        return on.map { effect in
            return effect.localizedTitle
        }.joined(separator: ", ")
    }

    /// The distortion that's on, or nil for none. Picking one turns the others off.
    var distortion: Effect? {
        get {
            return self.style.distortion
        }
        set {
            if let newValue {
                self.set(effect: newValue, on: true)
            } else if let current = self.style.distortion {
                self.set(effect: current, on: false)
            }
        }
    }

    /// The style's color as "#RRGGBB" (or "#RRGGBBAA" when it isn't fully opaque), exactly as
    /// stored in the TapCap file and drawn.
    var hexColor: String {
        return self.style.color.uppercased()
    }

    /// The color for the color picker, in sRGB, with its opacity. Setting it stores its exact
    /// "#RRGGBB" or "#RRGGBBAA".
    var pickerColor: NSColor? {
        get {
            let rgb = self.style.rgbColor
            return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: rgb.alpha)
        }
        set {
            guard let srgb = newValue?.usingColorSpace(.sRGB) else {
                return
            }

            self.style.color = RGBColor(red: srgb.redComponent, green: srgb.greenComponent, blue: srgb.blueComponent,
                                        alpha: srgb.alphaComponent).hex
        }
    }

    /// The color's opacity as a percentage, for showing beside its hex.
    var opacityText: String {
        return "\(Int((self.style.rgbColor.alpha * 100).rounded()))%"
    }

    /// Sets the color from a swatch or typed hex ("#FF0000", "ff0000", or with opacity
    /// "#FF000080"). Anything that isn't a hex color is ignored, and false is returned.
    @discardableResult
    func setColor(hex: String) -> Bool {
        let trimmed = hex.trimmingCharacters(in: .whitespaces)

        guard let color = RGBColor(hex: trimmed) else {
            return false
        }

        self.style.color = color.hex
        return true
    }

    /// Shows a TapCap file's style. Tweaks to other styles are forgotten, since they belonged to
    /// the file shown before.
    func load(style: TouchStyle) {
        self.isLoading = true
        self.style = style
        self.tweaks = [:]
        self.isLoading = false
    }

    /// Switches styles, keeping this one's tweaks for when it's picked again. Color and size
    /// carry over to the new style.
    func select(kind: IndicatorKind) {
        if kind == self.kind {
            return
        }

        self.tweaks[self.kind] = self.style
        var next = self.tweaks[kind] ?? TouchStyle.tuned(kind: kind)
        next.color = self.style.color
        next.touchSize = self.style.touchSize
        self.style = next
    }

    func isOn(effect: Effect) -> Bool {
        return self.style.isOn(effect: effect)
    }

    /// Turns an effect on (with the preset's tuning for it) or off.
    func set(effect: Effect, on: Bool) {
        self.style = self.style.turning(effect: effect, on: on, tuning: self.customPreset?.effects)
    }

    /// Puts everything back to how the preset comes, whatever the selected take has: color, size, and effects too,
    /// which picking a built-in preset keeps.
    func reloadPreset() {
        if let customPreset = self.customPreset {
            self.style = customPreset.style
        } else if let preset = self.style.startingPreset {
            self.style = preset.applied(keeping: preset.style)
        }
    }

    private func changed() {
        if !self.isLoading {
            self.styleChanged?()
        }
    }
}

/// A style to compare changes with while previewing.
struct HeldStyle {
    let style: TouchStyle

    /// Whether it's the style of the take that was selected.
    let isTakes: Bool
}
