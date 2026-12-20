//
//  AdvancedSettingsView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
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
            self.slider("Fill opacity", \.fillOpacity, range: 0...1)
            self.slider("Outline opacity", \.outlineOpacity, range: 0...1)
            self.slider("Outline width", \.outlineWidth, range: 0...0.25)
            self.slider("Glow opacity", \.glowOpacity, range: 0...1)
            self.slider("Glow size", \.glowSize, range: 1...3)
        }

        self.indicatorSettings

        Section("Motion") {
            self.slider("Pop-in", \.timing.popIn, range: 0.01...0.4, unit: "s")
            self.slider("Starting size", \.timing.startScale, range: 0...1)
            self.slider("Tap hold", \.timing.hold, range: 0...1, unit: "s")
            self.slider("Fade-out", \.timing.fadeOut, range: 0.02...1, unit: "s")
            self.slider("Swell while fading", \.timing.swell, range: 0...1)
            Toggle(isOn: self.$viewModel.style.timing.spring) {
                MarkedTitle(title: "Spring", isMarked: self.differs(\.timing.spring)) {
                    self.viewModel.reset(setting: \.timing.spring)
                }
            }

            if self.viewModel.style.timing.spring {
                self.slider("Bounce", \.timing.springBounce, range: 0...0.9)
            }
        }

        Section("Pulse (taps and long presses)") {
            Toggle(isOn: self.$viewModel.style.pulse.enabled) {
                MarkedTitle(title: "Pulse", isMarked: self.differs(\.pulse.enabled)) {
                    self.viewModel.reset(setting: \.pulse.enabled)
                }
            }

            if self.viewModel.style.pulse.enabled {
                self.slider("Delay", \.pulse.delay, range: 0...0.5, unit: "s")
                self.slider("Length", \.pulse.length, range: 0.05...1.5, unit: "s")
                self.slider("Growth", \.pulse.growth, range: 1...4, unit: "×")
                self.slider("Opacity", \.pulse.opacity, range: 0...1)
                self.slider("Width", \.pulse.width, range: 0.005...0.2)
            }
        }

        Section("Trail (swipes)") {
            Picker(selection: self.$viewModel.style.trail.kind) {
                ForEach(TrailKind.allCases, id: \.self) { kind in
                    Text(kind.title)
                        .tag(kind)
                }
            } label: {
                MarkedTitle(title: "Trail", isMarked: self.differs(\.trail.kind)) {
                    self.viewModel.reset(setting: \.trail.kind)
                }
            }

            if self.viewModel.style.trail.kind != .none {
                self.slider("Length", \.trail.length, range: 0.02...0.6, unit: "s")
                self.slider("Opacity", \.trail.opacity, range: 0...1)
                self.slider("Width", \.trail.width, range: 0.05...1.2)
                self.slider("Taper", \.trail.taper, range: 0...1)

                if self.viewModel.style.trail.kind == .comet {
                    self.slider("Sparkle", \.trail.sparkle, range: 0...1)
                }

                Stepper(value: self.$viewModel.style.trail.count, in: 1...20) {
                    MarkedTitle(title: "Count: \(self.viewModel.style.trail.count)", isMarked: self.differs(\.trail.count)) {
                        self.viewModel.reset(setting: \.trail.count)
                    }
                }
            }

            self.slider("Shortest swipe", \.minimumSwipe, range: 0...0.5, unit: "s")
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
                self.slider(control.title, keyPath, range: range, unit: unit ?? "")

            case .count(let keyPath, let range):
                Stepper(value: self.$viewModel.style[dynamicMember: keyPath], in: range) {
                    MarkedTitle(title: "\(control.title): \(self.viewModel.style[keyPath: keyPath])", isMarked: self.differs(keyPath)) {
                        self.viewModel.reset(setting: keyPath)
                    }
                }
            }
        }
    }

    /// A slider for one of the style's settings, marked when it differs from the take's.
    private func slider(_ title: String, _ keyPath: WritableKeyPath<TouchStyle, Double>, range: ClosedRange<Double>, unit: String = "") -> some View {
        return SettingSlider(title: title, value: self.$viewModel.style[dynamicMember: keyPath], range: range, unit: unit,
                             isMarked: self.differs(keyPath)) {
            self.viewModel.reset(setting: keyPath)
        }
    }

    private func differs<Value: Equatable>(_ keyPath: KeyPath<TouchStyle, Value>) -> Bool {
        return self.viewModel.differences.differs(setting: keyPath)
    }
}
