//
//  StyleEditorView.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import ColorSelector
import SwiftUI

/// Every style setting, under a pinned preview that stays in view while the settings scroll.
struct StyleEditorView: View {
    @Bindable var viewModel: StyleEditorViewModel
    @Bindable var previewViewModel: StylePreviewViewModel

    var body: some View {
        VStack(spacing: 0) {
            StylePreviewStrip(viewModel: self.previewViewModel)

            Divider()

            self.settings
        }
    }

    private var settings: some View {
        Form {
            Section("Style") {
                Picker("Style", selection: self.styleSelection) {
                    ForEach(IndicatorKind.allCases, id: \.self) { kind in
                        Text(kind.title)
                            .tag(kind)
                    }
                }

                Picker("Preset", selection: self.$viewModel.presetID) {
                    ForEach(self.viewModel.presets) { preset in
                        Text(preset.name)
                            .tag(preset.id)
                    }

                    // Shown only once the style has been changed from every preset.
                    if self.viewModel.presetID == StyleEditorViewModel.customPresetID {
                        Text("Custom")
                            .tag(StyleEditorViewModel.customPresetID)
                    }
                }

                // Fire burns in fire colors, and Prism in the rainbow's.
                if self.viewModel.kind != .fire && !self.viewModel.isOn(effect: .prism) {
                    ColorRow(viewModel: self.viewModel)
                }

                SettingSlider(title: "Touch Size", value: self.$viewModel.style.touchSize, range: 30...200, unit: "px")
            }

            if !self.viewModel.lightingEffects.isEmpty {
                Section("Lighting Effects") {

                    // A drop-down of checkmarked items: any number can be on.
                    LabeledContent("Lighting") {
                        Menu(self.viewModel.lightingSummary) {
                            ForEach(self.viewModel.lightingEffects, id: \.self) { effect in
                                Toggle(effect.title, isOn: self.binding(effect: effect))
                            }
                        }
                        .fixedSize()
                    }
                }
            }

            if !self.viewModel.distortionEffects.isEmpty {
                Section {
                    Picker("Distortion", selection: self.$viewModel.distortion) {
                        Text("None")
                            .tag(nil as Effect?)

                        ForEach(self.viewModel.distortionEffects, id: \.self) { effect in
                            Text(effect.title)
                                .tag(effect as Effect?)
                        }
                    }
                    .pickerStyle(.menu)
                } header: {
                    Text("Distortion Effects")
                } footer: {
                    DistortionNote()
                }
            }

            Section {
                Button(self.viewModel.showsAdvanced ? "Hide Advanced" : "Advanced…") {
                    self.viewModel.showsAdvanced.toggle()
                }
            }

            if self.viewModel.showsAdvanced {
                self.advancedSettings
            }
        }
        .formStyle(.grouped)
    }

    /// Every other setting, behind the Advanced button. Changing any of them makes the preset Custom.
    @ViewBuilder private var advancedSettings: some View {
        if self.viewModel.kind == .fire {
            self.indicatorSettings
        } else {
            self.shapeSettings
        }

        // Effects are add-ons, so their settings come after everything else.
        self.effectSettings

        Section {
            Button("Reset \(self.viewModel.kind.title)") {
                self.viewModel.reset()
            }
        }
    }

    /// The settings of each effect that's on.
    @ViewBuilder private var effectSettings: some View {
        if self.viewModel.isOn(effect: .neon) {
            Section("Neon Effect") {
                SettingSlider(title: "Core heat", value: self.$viewModel.style.neon.core, range: 0...1)
                SettingSlider(title: "Bloom", value: self.$viewModel.style.neon.bloom, range: 0.05...0.8)
                SettingSlider(title: "Bloom opacity", value: self.$viewModel.style.neon.bloomOpacity, range: 0...1)
                SettingSlider(title: "Flicker", value: self.$viewModel.style.neon.flicker, range: 0...1)

                if self.viewModel.kind == .sonar {
                    SettingSlider(title: "Wake", value: self.$viewModel.style.neon.wake, range: 0...0.8)
                }
            }
        }

        if self.viewModel.isOn(effect: .plasma) {
            Section("Plasma Effect") {
                SettingSlider(title: "Turbulence", value: self.$viewModel.style.plasma.turbulence, range: 0...1)
                SettingSlider(title: "Speed", value: self.$viewModel.style.plasma.speed, range: 0...8)

                // With Neon on, Plasma uses Neon's light.
                if !self.viewModel.isOn(effect: .neon) {
                    SettingSlider(title: "Core heat", value: self.$viewModel.style.plasma.core, range: 0...1)
                    SettingSlider(title: "Bloom", value: self.$viewModel.style.plasma.bloom, range: 0.05...0.8)
                }
            }
        }

        if self.viewModel.isOn(effect: .radiant) {
            Section("Radiant Effect") {
                SettingSlider(title: "Core heat", value: self.$viewModel.style.radiant.core, range: 0...1)
                SettingSlider(title: "Reach", value: self.$viewModel.style.radiant.reach, range: 0.3...2, unit: "×")
                SettingSlider(title: "Falloff", value: self.$viewModel.style.radiant.falloff, range: 1...10)
                SettingSlider(title: "Opacity", value: self.$viewModel.style.radiant.opacity, range: 0...1)
                SettingSlider(title: "Shimmer", value: self.$viewModel.style.radiant.shimmer, range: 0...1)
            }
        }

        if self.viewModel.isOn(effect: .prism) {
            Section("Prism Effect") {
                SettingSlider(title: "Amount", value: self.$viewModel.style.prism.amount, range: 0...1)
                SettingSlider(title: "Speed", value: self.$viewModel.style.prism.speed, range: 0...2)
                SettingSlider(title: "Rainbows", value: self.$viewModel.style.prism.bands, range: 0...4)
            }
        }

        if self.viewModel.isOn(effect: .glint) {
            Section("Glint Effect") {
                SettingSlider(title: "Size", value: self.$viewModel.style.glint.size, range: 0.2...2, unit: "×")
                SettingSlider(title: "Life", value: self.$viewModel.style.glint.life, range: 0.1...1, unit: "s")
                SettingSlider(title: "Spin", value: self.$viewModel.style.glint.spin, range: 0...180, unit: "°")
            }
        }

        if self.viewModel.isOn(effect: .charge) {
            Section("Charge Effect") {
                SettingSlider(title: "Long press full after", value: self.$viewModel.style.charge.fullAfter, range: 0.2...3, unit: "s")
                SettingSlider(title: "Flash size", value: self.$viewModel.style.charge.flash, range: 1...3, unit: "×")
                SettingSlider(title: "Flash length", value: self.$viewModel.style.charge.flashLength, range: 0.1...1, unit: "s")
                Stepper("Motes: \(self.viewModel.style.charge.motes)", value: self.$viewModel.style.charge.motes, in: 0...24)
            }
        }

        if self.viewModel.isOn(effect: .ripple) {
            Section {
                SettingSlider(title: "Strength", value: self.$viewModel.style.ripple.strength, range: 0...0.4)
                SettingSlider(title: "Wavelength", value: self.$viewModel.style.ripple.wavelength, range: 0.05...0.6)
                SettingSlider(title: "Reach", value: self.$viewModel.style.ripple.reach, range: 0.5...5, unit: "×")
                SettingSlider(title: "Length", value: self.$viewModel.style.ripple.length, range: 0.2...2, unit: "s")
                SettingSlider(title: "Light and shade", value: self.$viewModel.style.ripple.highlight, range: 0...1)
            } header: {
                Text("Ripple Effect")
            }
        }

        if self.viewModel.isOn(effect: .glass) {
            Section {
                SettingSlider(title: "Size", value: self.$viewModel.style.glass.size, range: 0.5...2.5, unit: "×")
                SettingSlider(title: "Magnify", value: self.$viewModel.style.glass.magnify, range: 1...2.5, unit: "×")
                SettingSlider(title: "Rim bend", value: self.$viewModel.style.glass.refraction, range: 0...0.4)
                SettingSlider(title: "Color fringe", value: self.$viewModel.style.glass.fringe, range: 0...1)
                SettingSlider(title: "Rim light", value: self.$viewModel.style.glass.highlight, range: 0...1)
            } header: {
                Text("Glass Effect")
            }
        }

        if self.viewModel.isOn(effect: .dent) {
            Section {
                SettingSlider(title: "Size", value: self.$viewModel.style.dent.size, range: 0.5...3, unit: "×")
                SettingSlider(title: "Depth", value: self.$viewModel.style.dent.depth, range: 0...1)
                SettingSlider(title: "Wobble", value: self.$viewModel.style.dent.wobble, range: 0...0.9)
                SettingSlider(title: "Shade", value: self.$viewModel.style.dent.shade, range: 0...1)
            } header: {
                Text("Dent Effect")
            }
        }

        if self.viewModel.isOn(effect: .shockwave) {
            Section {
                SettingSlider(title: "Strength", value: self.$viewModel.style.shockwave.strength, range: 0...0.4)
                SettingSlider(title: "Width", value: self.$viewModel.style.shockwave.width, range: 0.03...0.5)
                SettingSlider(title: "Reach", value: self.$viewModel.style.shockwave.reach, range: 0.5...6, unit: "×")
                SettingSlider(title: "Length", value: self.$viewModel.style.shockwave.length, range: 0.15...1.5, unit: "s")
                SettingSlider(title: "Color split", value: self.$viewModel.style.shockwave.split, range: 0...1)
            } header: {
                Text("Shockwave Effect")
            }
        }

        if self.viewModel.isOn(effect: .smear) {
            Section {
                SettingSlider(title: "Amount", value: self.$viewModel.style.smear.amount, range: 0...1.5)
                SettingSlider(title: "Width", value: self.$viewModel.style.smear.width, range: 0.1...1.5)
                SettingSlider(title: "Length", value: self.$viewModel.style.smear.length, range: 0.05...0.8, unit: "s")
                SettingSlider(title: "Settle", value: self.$viewModel.style.smear.settle, range: 0.05...1.5, unit: "s")
            } header: {
                Text("Smear Effect (swipes)")
            }
        }

        if self.viewModel.isOn(effect: .glitch) {
            Section {
                SettingSlider(title: "Size", value: self.$viewModel.style.glitch.size, range: 0.5...4, unit: "×")
                SettingSlider(title: "Length", value: self.$viewModel.style.glitch.length, range: 0.1...1.5, unit: "s")
                SettingSlider(title: "Slice jump", value: self.$viewModel.style.glitch.shift, range: 0...0.6)
                SettingSlider(title: "Color split", value: self.$viewModel.style.glitch.split, range: 0...0.2)
            } header: {
                Text("Glitch Effect")
            }
        }

        if self.viewModel.isOn(effect: .sparks) {
            Section("Sparks Effect") {
                Stepper("Count: \(self.viewModel.style.sparks.count)", value: self.$viewModel.style.sparks.count, in: 1...40)
                SettingSlider(title: "Reach", value: self.$viewModel.style.sparks.reach, range: 0.2...3, unit: "×")
                SettingSlider(title: "Life", value: self.$viewModel.style.sparks.life, range: 0.1...1.5, unit: "s")
                SettingSlider(title: "Size", value: self.$viewModel.style.sparks.size, range: 0.01...0.1)
            }
        }
    }

    /// The settings for every style but Fire, which draws its own way.
    @ViewBuilder private var shapeSettings: some View {
        Section("Appearance") {
            SettingSlider(title: "Fill opacity", value: self.$viewModel.style.fillOpacity, range: 0...1)
            SettingSlider(title: "Outline opacity", value: self.$viewModel.style.outlineOpacity, range: 0...1)
            SettingSlider(title: "Outline width", value: self.$viewModel.style.outlineWidth, range: 0...0.25)
            SettingSlider(title: "Glow opacity", value: self.$viewModel.style.glowOpacity, range: 0...1)
            SettingSlider(title: "Glow size", value: self.$viewModel.style.glowSize, range: 1...3)
        }

        self.indicatorSettings

        Section("Motion") {
            SettingSlider(title: "Pop-in", value: self.$viewModel.style.timing.popIn, range: 0.01...0.4, unit: "s")
            SettingSlider(title: "Starting size", value: self.$viewModel.style.timing.startScale, range: 0...1)
            SettingSlider(title: "Tap hold", value: self.$viewModel.style.timing.hold, range: 0...1, unit: "s")
            SettingSlider(title: "Fade-out", value: self.$viewModel.style.timing.fadeOut, range: 0.02...1, unit: "s")
            SettingSlider(title: "Swell while fading", value: self.$viewModel.style.timing.swell, range: 0...1)
            Toggle("Spring", isOn: self.$viewModel.style.timing.spring)

            if self.viewModel.style.timing.spring {
                SettingSlider(title: "Bounce", value: self.$viewModel.style.timing.springBounce, range: 0...0.9)
            }
        }

        Section("Pulse (taps and long presses)") {
            Toggle("Pulse", isOn: self.$viewModel.style.pulse.enabled)

            if self.viewModel.style.pulse.enabled {
                SettingSlider(title: "Delay", value: self.$viewModel.style.pulse.delay, range: 0...0.5, unit: "s")
                SettingSlider(title: "Length", value: self.$viewModel.style.pulse.length, range: 0.05...1.5, unit: "s")
                SettingSlider(title: "Growth", value: self.$viewModel.style.pulse.growth, range: 1...4, unit: "×")
                SettingSlider(title: "Opacity", value: self.$viewModel.style.pulse.opacity, range: 0...1)
                SettingSlider(title: "Width", value: self.$viewModel.style.pulse.width, range: 0.005...0.2)
            }
        }

        Section("Trail (swipes)") {
            Picker("Trail", selection: self.$viewModel.style.trail.kind) {
                ForEach(TrailKind.allCases, id: \.self) { kind in
                    Text(kind.title)
                        .tag(kind)
                }
            }

            if self.viewModel.style.trail.kind != .none {
                SettingSlider(title: "Length", value: self.$viewModel.style.trail.length, range: 0.02...0.6, unit: "s")
                SettingSlider(title: "Opacity", value: self.$viewModel.style.trail.opacity, range: 0...1)
                SettingSlider(title: "Width", value: self.$viewModel.style.trail.width, range: 0.05...1.2)
                SettingSlider(title: "Taper", value: self.$viewModel.style.trail.taper, range: 0...1)

                if self.viewModel.style.trail.kind == .comet {
                    SettingSlider(title: "Sparkle", value: self.$viewModel.style.trail.sparkle, range: 0...1)
                }
                Stepper("Count: \(self.viewModel.style.trail.count)", value: self.$viewModel.style.trail.count, in: 1...20)
            }

            SettingSlider(title: "Shortest swipe", value: self.$viewModel.style.minimumSwipe, range: 0...0.5, unit: "s")
        }
    }

    /// Settings that belong to the chosen shape.
    @ViewBuilder private var indicatorSettings: some View {
        switch self.viewModel.style.indicator {
        case .halo:
            Section("Halo") {
                SettingSlider(title: "Band width", value: self.$viewModel.style.settings.haloWidth, range: 0...0.6)
                SettingSlider(title: "Softness", value: self.$viewModel.style.settings.haloSoftness, range: 0...0.8)
            }

        case .sonar:
            Section("Sonar") {
                Stepper("Rings: \(self.viewModel.style.settings.sonarRings)", value: self.$viewModel.style.settings.sonarRings, in: 1...8)
                SettingSlider(title: "Interval", value: self.$viewModel.style.settings.sonarInterval, range: 0.02...0.5, unit: "s")
                SettingSlider(title: "Growth", value: self.$viewModel.style.settings.sonarGrowth, range: 1...5, unit: "×")
                SettingSlider(title: "Length", value: self.$viewModel.style.settings.sonarLength, range: 0.1...1.5, unit: "s")
            }

        case .ringBurst:
            Section("Ring Burst") {
                SettingSlider(title: "Start size", value: self.$viewModel.style.settings.burstStart, range: 0.1...1.5, unit: "×")
                SettingSlider(title: "End size", value: self.$viewModel.style.settings.burstEnd, range: 0.5...4, unit: "×")
                SettingSlider(title: "Hole speed", value: self.$viewModel.style.settings.burstHoleSpeed, range: 1...8)
                SettingSlider(title: "Length", value: self.$viewModel.style.settings.burstLength, range: 0.1...1.5, unit: "s")
            }

        case .fire:
            // How the ring lights is the preset's choice, so it isn't repeated here.
            Section("Fire") {
                SettingSlider(title: "Lighting time", value: self.$viewModel.style.settings.fireTravel, range: 0.05...1.5, unit: "s")
                SettingSlider(title: "Flame reach", value: self.$viewModel.style.settings.fireReach, range: 0.1...1.5, unit: "×")
                SettingSlider(title: "Swipe trail", value: self.$viewModel.style.settings.fireTrail, range: 0...1, unit: "s")
                SettingSlider(title: "Burns after lift", value: self.$viewModel.style.settings.fireDwell, range: 0...1.5, unit: "s")
                SettingSlider(title: "Burnout", value: self.$viewModel.style.settings.fireBurnout, range: 0.1...2, unit: "s")
                SettingSlider(title: "Tap hold", value: self.$viewModel.style.timing.hold, range: 0...1, unit: "s")
                SettingSlider(title: "Shortest swipe", value: self.$viewModel.style.minimumSwipe, range: 0...0.5, unit: "s")
            }

        case .ring:
            EmptyView()
        }
    }

    private var styleSelection: Binding<IndicatorKind> {
        return Binding(
            get: {
                return self.viewModel.kind
            },
            set: { kind in
                self.viewModel.select(kind: kind)
            }
        )
    }

    private func binding(effect: Effect) -> Binding<Bool> {
        return Binding(
            get: {
                return self.viewModel.isOn(effect: effect)
            },
            set: { on in
                self.viewModel.set(effect: effect, on: on)
            }
        )
    }
}

/// Explains what a distortion effect means for the overlay video.
private struct DistortionNote: View {
    var body: some View {
        Text("One at a time. A distortion redraws the app's own pixels, so touch-overlay.mov carries a copy of them under each touch: in your editor, grade or color-correct the recording and the overlay together, or the copy won't match.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

/// The preview: a stage in the preview's own background color with the gesture repeating in
/// the middle, and a slim bar to pick the gesture and the background. With the gesture off, only
/// the bar shows.
private struct StylePreviewStrip: View {
    @Bindable var viewModel: StylePreviewViewModel

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Touch Preview", detail: nil)

            if self.viewModel.gesture != .off {
                MetalView(source: self.viewModel)
                    .frame(width: 240, height: 240)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(self.backdropColor)
            }

            HStack {
                Picker("Gesture", selection: self.$viewModel.gesture) {
                    ForEach(StylePreviewViewModel.Gesture.allCases, id: \.self) { gesture in
                        Text(gesture.title)
                            .tag(gesture)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .labelsHidden()
                .fixedSize()
                .help("Repeat a gesture here in the current style, to see your changes as you make them")

                Spacer()

                if self.viewModel.gesture != .off {
                    ForEach(StylePreviewViewModel.Backdrop.allCases, id: \.self) { backdrop in
                        BackdropSwatch(backdrop: backdrop, isSelected: backdrop == self.viewModel.backdrop) {
                            self.viewModel.select(backdrop: backdrop)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }

    private var backdropColor: Color {
        switch self.viewModel.backdrop {
        case .black:
            return .black

        case .white:
            return .white
        }
    }
}

/// A round swatch that picks the preview's background.
private struct BackdropSwatch: View {
    let backdrop: StylePreviewViewModel.Backdrop
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button {
            self.select()
        } label: {
            Circle()
                .fill(self.backdrop == .black ? Color.black : Color.white)
                .frame(width: 16, height: 16)
                .overlay {
                    Circle()
                        .strokeBorder(self.isSelected ? Color.accentColor : Color.secondary.opacity(0.6), lineWidth: self.isSelected ? 2 : 1)
                }
                .padding(2)
        }
        .buttonStyle(.plain)
        .help("\(self.backdrop.title) background")
        .accessibilityLabel("\(self.backdrop.title) background")
        .accessibilityAddTraits(self.isSelected ? .isSelected : [])
    }
}

/// A labeled slider with its value.
struct SettingSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var unit: String = ""

    var body: some View {
        LabeledContent {
            HStack {
                Slider(value: self.$value, in: self.range)

                Text(self.formatted)
                    .monospacedDigit()
                    .frame(width: 64, alignment: .trailing)
                    .foregroundStyle(.secondary)
            }
        } label: {
            Text(self.title)
        }
    }

    private var formatted: String {
        if self.unit == "px" {
            return "\(Int(self.value.rounded())) px"
        }

        let number = String(format: self.range.upperBound > 2 ? "%.2f" : "%.3f", self.value)
        return self.unit.isEmpty ? number : "\(number) \(self.unit)"
    }
}

/// The color: a button showing it, which opens a popover (ColorSelector) with a full picker
/// (saturation and brightness, hue, an eyedropper), our swatches, and the exact hex value at the
/// bottom, which can be typed. Everything stays in the popover; nothing opens the system color
/// panel's separate window.
private struct ColorRow: View {
    @Bindable var viewModel: StyleEditorViewModel

    var body: some View {
        // `footer:` named: ColorSelector also has an initializer whose trailing closure is a
        // label shown in the row, not in the popover.
        ColorSelector("Color", nsColor: self.$viewModel.pickerColor, arrowEdge: .bottom, footer: {
            HexField(viewModel: self.viewModel)
        })
        .showsAlpha(true)
        .pickerSize(.constant(CGSize(width: 200, height: 360)))
        .environment(\.swatchColors, Self.swatches)
    }

    /// Our swatches, from their exact hex values.
    private static let swatches: [NSColor] = StyleEditorViewModel.swatches.map { swatch in
        let rgb = RGBColor(hex: swatch.hex) ?? .white
        return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }
}

/// The color's exact hex value, which can be typed ("#FF3B30" or "ff3b30").
private struct HexField: View {
    let viewModel: StyleEditorViewModel

    @State private var typed = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        HStack {
            Text("Hex")
                .foregroundStyle(.secondary)

            TextField("Hex", text: self.$typed, prompt: Text("#RRGGBBAA"))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .font(.body.monospaced())
                .focused(self.$isTyping)
                .onSubmit {
                    self.commit()
                }

            Text(self.viewModel.opacityText)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .help("Opacity: set it with the slider above, or as the last two hex digits.")
        }
        .onAppear {
            self.typed = self.viewModel.hexColor
        }
        // The picker or a swatch changed the color: show its hex, even if the field has focus
        // (in a popover it can have focus without anyone typing).
        .onChange(of: self.viewModel.hexColor) { oldHex, hex in
            self.typed = hex
        }
        .onChange(of: self.isTyping) { wasTyping, typing in
            if !typing {
                self.commit()
            }
        }
    }

    /// Applies what was typed, or puts the real value back if it isn't a hex color.
    private func commit() {
        self.viewModel.setColor(hex: self.typed)
        self.typed = self.viewModel.hexColor
    }
}

#Preview("Style panel at its fixed width") {
    let editor = StyleEditorViewModel()

    StyleEditorView(viewModel: editor, previewViewModel: StylePreviewViewModel(editor: editor))
        .frame(width: 420, height: 640)
}
