//
//  StyleEditorView.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import SwiftUI

/// Every style setting.
struct StyleEditorView: View {
    @Bindable var viewModel: StyleEditorViewModel

    /// Told when color sampling changes, so the Live Simulator resamples.
    let liveSimulatorViewModel: LiveSimulatorViewModel

    var body: some View {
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

                ColorPicker("Color", selection: self.$viewModel.color, supportsOpacity: false)
                SettingSlider(title: "Size", value: self.$viewModel.style.size, range: 30...300, unit: "px")
                Toggle("Color from the screen", isOn: self.$viewModel.sampling.enabled)
                    .help("Each touch takes the most vivid color under it, so it matches what was tapped.")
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
        .onChange(of: self.viewModel.sampling) {
            self.liveSimulatorViewModel.updateSampledColors()
        }
    }

    /// Every other setting, behind the Advanced button. Changing any of them makes the preset Custom.
    @ViewBuilder private var advancedSettings: some View {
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

        Section("Ripple (taps and long presses)") {
            Toggle("Ripple", isOn: self.$viewModel.style.ripple.enabled)

            if self.viewModel.style.ripple.enabled {
                SettingSlider(title: "Delay", value: self.$viewModel.style.ripple.delay, range: 0...0.5, unit: "s")
                SettingSlider(title: "Length", value: self.$viewModel.style.ripple.length, range: 0.05...1.5, unit: "s")
                SettingSlider(title: "Growth", value: self.$viewModel.style.ripple.growth, range: 1...4, unit: "×")
                SettingSlider(title: "Opacity", value: self.$viewModel.style.ripple.opacity, range: 0...1)
                SettingSlider(title: "Width", value: self.$viewModel.style.ripple.width, range: 0.005...0.2)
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
                Stepper("Count: \(self.viewModel.style.trail.count)", value: self.$viewModel.style.trail.count, in: 1...20)
            }

            SettingSlider(title: "Shortest swipe", value: self.$viewModel.style.minimumSwipe, range: 0...0.5, unit: "s")
        }

        if self.viewModel.sampling.enabled {
            Section("Color from the screen") {
                SettingSlider(title: "Sample radius", value: self.$viewModel.sampling.radius, range: 2...120, unit: "px")
                SettingSlider(title: "Minimum vividness", value: self.$viewModel.sampling.minimumVividness, range: 0...1)
            }
        }

        Section {
            Button("Reset \(self.viewModel.kind.title)") {
                self.viewModel.reset()
            }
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
