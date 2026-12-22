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
                              help: control.localizedHelp, isMarked: self.differs(keyPath)) {
                    self.viewModel.reset(setting: keyPath)
                }

            case .stepper(let keyPath, let range):
                LabeledContent {
                    HStack {
                        Text(self.viewModel.style[keyPath: keyPath], format: .number)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)

                        Stepper(.core(name: control.title), value: self.$viewModel.style[dynamicMember: keyPath], in: range)
                            .labelsHidden()
                    }
                } label: {
                    self.title(.core(name: control.title), control: control, keyPath: keyPath)
                }

            case .toggle(let keyPath):
                Toggle(isOn: self.$viewModel.style[dynamicMember: keyPath]) {
                    self.title(.core(name: control.title), control: control, keyPath: keyPath)
                }
                .tint(.raspberry)

            case .trailMenu(let keyPath):
                Picker(selection: self.$viewModel.style[dynamicMember: keyPath]) {
                    ForEach(TrailKind.allCases, id: \.self) { kind in
                        Text(.core(name: kind.title))
                            .tag(kind)
                    }
                } label: {
                    self.title(.core(name: control.title), control: control, keyPath: keyPath)
                }
            }
        }
    }

    /// A control's title, with its ? button, marked when the setting differs from the take's.
    private func title<Value: Equatable>(_ title: LocalizedStringResource, control: SettingControl, keyPath: WritableKeyPath<TouchStyle, Value>) -> some View {
        return MarkedTitle(title: title, isMarked: self.differs(keyPath), help: control.localizedHelp) {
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
