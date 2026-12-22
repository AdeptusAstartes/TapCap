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
        ForEach(self.viewModel.settings, id: \.title) { section in
            Section(.core(name: section.title)) {
                self.rows(controls: section.controls)
            }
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

    /// One row for each control, by its kind.
    private func rows(controls: [SettingControl]) -> some View {
        ForEach(controls, id: \.id) { control in
            switch control.kind {
            case .slider(let keyPath, let range, let unit):
                SettingSlider(title: .core(name: control.title), value: self.$viewModel.style[dynamicMember: keyPath], range: range, unit: unit ?? "",
                              help: control.localizedHelp, isChanged: self.differs(keyPath)) {
                    self.viewModel.reset(setting: keyPath)
                }

            case .stepper(let keyPath, let range):
                self.row(control: control, keyPath: keyPath) {
                    Text(self.viewModel.style[keyPath: keyPath], format: .number)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)

                    Stepper(.core(name: control.title), value: self.$viewModel.style[dynamicMember: keyPath], in: range)
                        .labelsHidden()
                }

            case .toggle(let keyPath):
                self.row(control: control, keyPath: keyPath) {
                    Toggle(.core(name: control.title), isOn: self.$viewModel.style[dynamicMember: keyPath])
                        .labelsHidden()
                        .tint(.raspberry)
                }

            case .trailMenu(let keyPath):
                self.row(control: control, keyPath: keyPath) {
                    Picker(.core(name: control.title), selection: self.$viewModel.style[dynamicMember: keyPath]) {
                        ForEach(TrailKind.allCases, id: \.self) { kind in
                            Text(.core(name: kind.title))
                                .tag(kind)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
    }

    /// A row for a control that isn't a slider.
    private func row<Value: Equatable, Content: View>(control: SettingControl, keyPath: WritableKeyPath<TouchStyle, Value>,
                                                      @ViewBuilder content: () -> Content) -> some View {
        return SettingRow(title: .core(name: control.title), help: control.localizedHelp, isChanged: self.differs(keyPath), reset: {
            self.viewModel.reset(setting: keyPath)
        }, control: content)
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

#Preview("Changed settings") {
    let app = AppViewModel()

    Form {
        AdvancedSettingsView(viewModel: app.styleEditor)
    }
    .formStyle(.grouped)
    .frame(width: 420, height: 1500)
    .onAppear {
        app.styleEditor.style.fillOpacity = 0.8
        app.styleEditor.style.outlineOpacity = 0.5
        app.styleEditor.style.timing.startScale = 0.2
        app.styleEditor.style.timing.swell = 0.6
        app.styleEditor.style.timing.spring = true
        app.styleEditor.style.trail.count = 9
        app.styleEditor.style.minimumSwipe = 0.3
    }
}
