//
//  StyleEditorView.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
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
                AdvancedSettingsView(viewModel: self.viewModel)
            }
        }
        .formStyle(.grouped)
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

#Preview("Style panel at its fixed width") {
    let editor = StyleEditorViewModel()

    StyleEditorView(viewModel: editor, previewViewModel: StylePreviewViewModel(editor: editor))
        .frame(width: 420, height: 640)
}
