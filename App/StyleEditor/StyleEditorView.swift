//
//  StyleEditorView.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import SwiftUI

/// Every style setting, under a pinned preview that stays in view while the settings scroll. When the style
/// differs from the take playing, a warning says so, and a dot marks each setting that differs.
struct StyleEditorView: View {
    @Bindable var viewModel: StyleEditorViewModel
    @Bindable var previewViewModel: StylePreviewViewModel
    let takesViewModel: TakesViewModel

    var body: some View {
        VStack(spacing: 0) {
            StylePreviewStrip(viewModel: self.previewViewModel)

            Divider()

            self.settings
        }
    }

    private var settings: some View {
        Form {
            Section {
                Picker(selection: self.styleSelection) {
                    ForEach(IndicatorKind.allCases, id: \.self) { kind in
                        Text(kind.localizedTitle)
                            .tag(kind)
                    }
                } label: {
                    MarkedTitle(title: .styleTitle, isMarked: self.viewModel.differences.styleDiffers) {
                        self.viewModel.resetStyle()
                    }
                }

                Picker(selection: self.$viewModel.presetID) {
                    ForEach(self.viewModel.presets) { preset in
                        Text(.core(name: preset.name))
                            .tag(preset.id)
                    }

                    // Shown only once the style has been changed from every preset: "Trace (Custom)".
                    if self.viewModel.presetID == StyleEditorViewModel.customPresetID {
                        Text(self.viewModel.customPresetTitle)
                            .tag(StyleEditorViewModel.customPresetID)
                    }
                } label: {
                    MarkedTitle(title: .stylePreset, isMarked: self.viewModel.differences.presetDiffers) {
                        self.viewModel.resetPreset()
                    }
                }

                // Fire burns in fire colors, and Prism in the rainbow's.
                if self.viewModel.style.usesColor {
                    ColorRow(viewModel: self.viewModel)
                }

                SettingSlider(title: .styleTouchSize, value: self.$viewModel.style.touchSize, range: 30...200, unit: "px",
                              isMarked: self.viewModel.differences.sizeDiffers) {
                    self.viewModel.reset(setting: \.touchSize)
                }
            } header: {
                StyleSectionHeader(viewModel: self.viewModel)
            }

            if !self.viewModel.lightingEffects.isEmpty {
                Section(.styleLightingTitle) {

                    // A drop-down of checkmarked items: any number can be on.
                    LabeledContent {
                        Menu(self.viewModel.lightingSummary) {
                            ForEach(self.viewModel.lightingEffects, id: \.self) { effect in
                                Toggle(self.viewModel.menuTitle(effect: effect), isOn: self.binding(effect: effect))
                            }
                        }
                        .fixedSize()
                    } label: {
                        MarkedTitle(title: .styleLighting, isMarked: self.viewModel.differences.differs(effects: self.viewModel.lightingEffects)) {
                            self.viewModel.reset(effects: self.viewModel.lightingEffects)
                        }
                    }
                }
            }

            if !self.viewModel.distortionEffects.isEmpty {
                Section {
                    Picker(selection: self.$viewModel.distortion) {
                        Text(.styleEffectsNone)
                            .tag(nil as Effect?)

                        ForEach(self.viewModel.distortionEffects, id: \.self) { effect in
                            Text(self.viewModel.menuTitle(effect: effect))
                                .tag(effect as Effect?)
                        }
                    } label: {
                        MarkedTitle(title: .styleDistortion, isMarked: self.viewModel.differences.differs(effects: self.viewModel.distortionEffects)) {
                            self.viewModel.reset(effects: self.viewModel.distortionEffects)
                        }
                    }
                    .pickerStyle(.menu)
                } header: {
                    Text(.styleDistortionTitle)
                } footer: {
                    DistortionNote()
                }
            }

            Section {
                Button(self.viewModel.showsAdvanced ? .styleAdvancedHide : .styleAdvancedShow) {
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

/// The Style section's title. While the style differs from the selected take's, it says so, with a button that
/// resets everything, in the header's own line, so nothing below it moves.
private struct StyleSectionHeader: View {
    let viewModel: StyleEditorViewModel

    var body: some View {
        HStack {
            Text(.styleTitle)

            Spacer()

            if self.viewModel.differences.isDifferent {
                Text(.styleDifferent)
                    .foregroundStyle(.orange)

                Button(.styleReset) {
                    self.viewModel.resetStyle()
                }
                .buttonStyle(.link)
                .help(.styleResetHelp)
            }
        }
    }
}

/// Explains what a distortion effect means for the overlay video.
private struct DistortionNote: View {
    var body: some View {
        Text(.styleDistortionNote)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

#Preview("Style panel at its fixed width") {
    let app = AppViewModel()

    StyleEditorView(viewModel: app.styleEditor, previewViewModel: app.stylePreview, takesViewModel: app.takes)
        .frame(width: 420, height: 640)
}
