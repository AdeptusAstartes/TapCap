//
//  AdvancedSettingsView.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import SwiftUI

/// Every other style setting, behind the Advanced button. Changing any of them makes the preset Custom.
struct AdvancedSettingsView: View {
    @Bindable var viewModel: StyleEditorViewModel

    var body: some View {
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
                self.rows(controls: self.viewModel.controls(effect: effect))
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
                self.rows(controls: self.viewModel.styleControls)
            }
        }
    }

    /// A slider or stepper for each control.
    private func rows(controls: [SettingControl]) -> some View {
        ForEach(Array(controls.enumerated()), id: \.offset) { index, control in
            switch control.value {
            case .number(let keyPath, let range, let unit):
                SettingSlider(title: control.title, value: self.$viewModel.style[dynamicMember: keyPath], range: range, unit: unit ?? "")

            case .count(let keyPath, let range):
                Stepper("\(control.title): \(self.viewModel.style[keyPath: keyPath])", value: self.$viewModel.style[dynamicMember: keyPath], in: range)
            }
        }
    }
}
