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
                if self.viewModel.style.usesColor {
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
                                Toggle(self.viewModel.menuTitle(effect: effect), isOn: self.binding(effect: effect))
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
                            Text(self.viewModel.menuTitle(effect: effect))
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
        if self.viewModel.hasSharedSettings {
            self.shapeSettings
        } else {
            self.indicatorSettings
        }

        // Effects are add-ons, so their settings come after everything else.
        self.effectSettings

        Section {
            Button("Reset \(self.viewModel.kind.title)") {
                self.viewModel.reset()
            }
        }
    }

    /// The settings of each effect that's on, as each effect lists them.
    @ViewBuilder private var effectSettings: some View {
        ForEach(self.viewModel.effectsOn, id: \.self) { effect in
            Section(self.viewModel.settingsTitle(effect: effect)) {
                self.controls(self.viewModel.controls(effect: effect))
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

    /// Settings that belong to the chosen style, as the style lists them.
    @ViewBuilder private var indicatorSettings: some View {
        if !self.viewModel.styleControls.isEmpty {
            Section(self.viewModel.kind.title) {
                self.controls(self.viewModel.styleControls)
            }
        }
    }

    /// A slider or stepper for each control.
    private func controls(_ controls: [SettingControl]) -> some View {
        ForEach(Array(controls.enumerated()), id: \.offset) { index, control in
            switch control.value {
            case .number(let keyPath, let range, let unit):
                SettingSlider(title: control.title, value: self.$viewModel.style[dynamicMember: keyPath], range: range, unit: unit ?? "")

            case .count(let keyPath, let range):
                Stepper("\(control.title): \(self.viewModel.style[keyPath: keyPath])", value: self.$viewModel.style[dynamicMember: keyPath], in: range)
            }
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
