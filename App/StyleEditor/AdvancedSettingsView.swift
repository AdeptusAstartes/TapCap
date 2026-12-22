//
//  AdvancedSettingsView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// Every other style setting, behind the Advanced button, each with a ? button that says what it does. Changing
/// any of them makes the preset Custom.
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
            Button(.styleAdvancedReset(style: self.viewModel.kind.localizedTitle)) {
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
        Section(.advancedAppearance) {
            self.slider(.advancedFillOpacity, .advancedFillOpacityHelp, \.fillOpacity, range: 0...1)

            if self.viewModel.hasOutline {
                self.slider(.advancedOutlineOpacity, .advancedOutlineOpacityHelp, \.outlineOpacity, range: 0...1)
                self.slider(.advancedOutlineWidth, .advancedOutlineWidthHelp, \.outlineWidth, range: 0...0.25)
            }

            self.slider(.advancedGlowOpacity, .advancedGlowOpacityHelp, \.glowOpacity, range: 0...1)
            self.slider(.advancedGlowSize, .advancedGlowSizeHelp, \.glowSize, range: 1...3)
        }

        self.indicatorSettings

        Section(.advancedMotion) {
            self.slider(.advancedPopIn, .advancedPopInHelp, \.timing.popIn, range: 0.01...0.4, unit: "s")
            self.slider(.advancedStartingSize, .advancedStartingSizeHelp, \.timing.startScale, range: 0...1)
            self.slider(.advancedTapHold, .advancedTapHoldHelp, \.timing.hold, range: 0...1, unit: "s")
            self.slider(.advancedFadeOut, .advancedFadeOutHelp, \.timing.fadeOut, range: 0.02...1, unit: "s")
            self.slider(.advancedSwell, .advancedSwellHelp, \.timing.swell, range: 0...1)
            Toggle(isOn: self.$viewModel.style.timing.spring) {
                MarkedTitle(title: .advancedSpring, isMarked: self.differs(\.timing.spring), help: .advancedSpringHelp) {
                    self.viewModel.reset(setting: \.timing.spring)
                }
            }
            .tint(.raspberry)

            if self.viewModel.style.timing.spring {
                self.slider(.advancedBounce, .advancedBounceHelp, \.timing.springBounce, range: 0...0.9)
            }
        }

        Section(.advancedPulseTitle) {
            Toggle(isOn: self.$viewModel.style.pulse.enabled) {
                MarkedTitle(title: .advancedPulse, isMarked: self.differs(\.pulse.enabled), help: .advancedPulseHelp) {
                    self.viewModel.reset(setting: \.pulse.enabled)
                }
            }
            .tint(.raspberry)

            if self.viewModel.style.pulse.enabled {
                self.slider(.advancedDelay, .advancedDelayHelp, \.pulse.delay, range: 0...0.5, unit: "s")
                self.slider(.advancedLength, .advancedPulseLengthHelp, \.pulse.length, range: 0.05...1.5, unit: "s")
                self.slider(.advancedGrowth, .advancedGrowthHelp, \.pulse.growth, range: 1...4, unit: "×")
                self.slider(.advancedOpacity, .advancedPulseOpacityHelp, \.pulse.opacity, range: 0...1)
                self.slider(.advancedWidth, .advancedPulseWidthHelp, \.pulse.width, range: 0.005...0.2)
            }
        }

        Section(.advancedTrailTitle) {
            Picker(selection: self.$viewModel.style.trail.kind) {
                ForEach(TrailKind.allCases, id: \.self) { kind in
                    Text(.core(name: kind.title))
                        .tag(kind)
                }
            } label: {
                MarkedTitle(title: .advancedTrail, isMarked: self.differs(\.trail.kind), help: .advancedTrailHelp) {
                    self.viewModel.reset(setting: \.trail.kind)
                }
            }

            if self.viewModel.style.trail.kind != .none {
                self.slider(.advancedTrailLength, .advancedTrailLengthHelp, \.trail.length, range: 0.02...0.6, unit: "s")
                self.slider(.advancedOpacity, .advancedTrailOpacityHelp, \.trail.opacity, range: 0...1)

                // Ghosts are copies of the touch, so they have no width of their own.
                if self.viewModel.style.trail.kind != .ghosts {
                    self.slider(.advancedWidth, .advancedTrailWidthHelp, \.trail.width, range: 0.05...1.2)
                    self.slider(.advancedTaper, .advancedTaperHelp, \.trail.taper, range: 0...1)
                }

                if self.viewModel.style.trail.kind == .comet {
                    self.slider(.advancedSparkle, .advancedSparkleHelp, \.trail.sparkle, range: 0...1)
                }

                // Only these are made of separate marks.
                if self.viewModel.style.trail.kind == .ghosts || self.viewModel.style.trail.kind == .dots {
                    Stepper(value: self.$viewModel.style.trail.count, in: 1...20) {
                        MarkedTitle(title: .styleCount(setting: String(localized: .advancedCount), count: self.viewModel.style.trail.count), isMarked: self.differs(\.trail.count), help: .advancedCountHelp) {
                            self.viewModel.reset(setting: \.trail.count)
                        }
                    }
                }
            }

            self.slider(.advancedShortestSwipe, .advancedShortestSwipeHelp, \.minimumSwipe, range: 0...0.5, unit: "s")
        }
    }

    /// Settings that belong to the chosen style, as the style lists them.
    @ViewBuilder private var indicatorSettings: some View {
        if !self.viewModel.styleControls.isEmpty {
            Section(self.viewModel.kind.localizedTitle) {
                self.rows(controls: self.viewModel.styleControls)
            }
        }
    }

    /// A slider or stepper for each control.
    private func rows(controls: [SettingControl]) -> some View {
        ForEach(controls, id: \.id) { control in
            switch control.value {
            case .number(let keyPath, let range, let unit):
                self.slider(.core(name: control.title), control.localizedHelp, keyPath, range: range, unit: unit ?? "")

            case .count(let keyPath, let range):
                Stepper(value: self.$viewModel.style[dynamicMember: keyPath], in: range) {
                    MarkedTitle(title: .styleCount(setting: String(localized: .core(name: control.title)), count: self.viewModel.style[keyPath: keyPath]),
                                isMarked: self.differs(keyPath), help: control.localizedHelp) {
                        self.viewModel.reset(setting: keyPath)
                    }
                }
            }
        }
    }

    /// A slider for one of the style's settings, marked when it differs from the take's.
    private func slider(_ title: LocalizedStringResource, _ help: LocalizedStringResource, _ keyPath: WritableKeyPath<TouchStyle, Double>,
                        range: ClosedRange<Double>, unit: String = "") -> some View {
        return SettingSlider(title: title, value: self.$viewModel.style[dynamicMember: keyPath], range: range, unit: unit,
                             help: help, isMarked: self.differs(keyPath)) {
            self.viewModel.reset(setting: keyPath)
        }
    }

    private func differs<Value: Equatable>(_ keyPath: KeyPath<TouchStyle, Value>) -> Bool {
        return self.viewModel.differences.differs(setting: keyPath)
    }
}

#Preview("Advanced settings") {
    let app = AppViewModel()

    Form {
        AdvancedSettingsView(viewModel: app.styleEditor)
    }
    .formStyle(.grouped)
    .frame(width: 420, height: 1500)
}
