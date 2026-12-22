//
//  StyleEditorView.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import SwiftUI

/// Every style setting, under a pinned preview that stays in view while the settings scroll. When the style
/// differs from the take playing, a warning says so. Each setting that's been changed, from the take or,
/// with none, from the preset, has a reset arrow (see `StyleDifferences`).
struct StyleEditorView: View {
    @Bindable var viewModel: StyleEditorViewModel
    @Bindable var previewViewModel: StylePreviewViewModel
    let takesViewModel: TakesViewModel

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(title: String(localized: .styleEditorTitle)) {
                if self.viewModel.differences.isDifferent {
                    DifferenceWarning(viewModel: self.viewModel)
                }
            }

            StylePreviewStrip(viewModel: self.previewViewModel)

            Divider()

            self.settings
        }
    }

    private var settings: some View {
        Form {
            Section {
                StyleTiles(viewModel: self.viewModel)

                SettingRow(title: .stylePreset, isChanged: self.viewModel.differences.presetDiffers) {
                    self.viewModel.resetPreset()
                } control: {
                    self.presetPicker
                }
            } header: {
                HStack(spacing: 5) {
                    Text(.styleTitle)

                    ResetButton(title: .styleTitle, isChanged: self.viewModel.differences.styleDiffers) {
                        self.viewModel.resetStyle()
                    }
                }
            }

            // These stay as they are whichever style and preset are picked.
            Section {

                // Fire burns in fire colors, and Prism in the rainbow's.
                if self.viewModel.style.usesColor {
                    ColorRow(viewModel: self.viewModel)
                }

                SettingSlider(title: .styleTouchSize, value: self.$viewModel.style.touchSize, range: 30...200, unit: "px",
                              isChanged: self.viewModel.differences.sizeDiffers) {
                    self.viewModel.resetToTake(setting: \.touchSize)
                }
            }

            if !self.viewModel.lightingEffects.isEmpty {
                Section(.styleLightingTitle) {

                    // Any number can be on.
                    SettingRow(title: .styleLighting, isChanged: self.viewModel.differences.differs(effects: self.viewModel.lightingEffects)) {
                        self.viewModel.reset(effects: self.viewModel.lightingEffects)
                    } control: {
                        LightingEffectsButton(viewModel: self.viewModel)
                    }
                }
            }

            if !self.viewModel.distortionEffects.isEmpty {
                Section {
                    SettingRow(title: .styleDistortion, isChanged: self.viewModel.differences.differs(effects: self.viewModel.distortionEffects)) {
                        self.viewModel.reset(effects: self.viewModel.distortionEffects)
                    } control: {
                        self.distortionPicker
                    }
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

    private var presetPicker: some View {
        Picker(.stylePreset, selection: self.$viewModel.presetID) {
            ForEach(self.viewModel.presetGroups, id: \.title) { group in
                if let title = group.title {
                    Section(.core(name: title)) {
                        self.items(presets: group.presets)
                    }
                } else {
                    self.items(presets: group.presets)
                }
            }

            // Shown only once the style has been changed from every preset: "Trace (Custom)".
            if self.viewModel.presetID == StyleEditorViewModel.customPresetID {
                Text(self.viewModel.customPresetTitle)
                    .tag(StyleEditorViewModel.customPresetID)
            }
        }
        .labelsHidden()
        .fixedSize()
    }

    private var distortionPicker: some View {
        Picker(.styleDistortion, selection: self.$viewModel.distortion) {
            Text(.styleEffectsNone)
                .tag(nil as Effect?)

            ForEach(self.viewModel.distortionEffects, id: \.self) { effect in
                Text(self.viewModel.menuTitle(effect: effect))
                    .tag(effect as Effect?)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
    }

    /// The Preset menu's items for some presets.
    private func items(presets: [any StylePreset]) -> some View {
        ForEach(presets, id: \.id) { preset in
            Text(.core(name: preset.name))
                .tag(preset.id)
        }
    }
}

/// Says that the style differs from the selected take's, with a button that resets everything. In the panel's
/// header, so nothing below moves when it appears.
private struct DifferenceWarning: View {
    let viewModel: StyleEditorViewModel

    var body: some View {
        Text(.styleDifferent)
            .foregroundStyle(.orange)

        Button(.styleReset) {
            self.viewModel.resetStyle()
        }
        .buttonStyle(.link)
        .help(.styleResetHelp)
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

#Preview("Style Editor at its fixed width") {
    let app = AppViewModel()

    StyleEditorView(viewModel: app.styleEditor, previewViewModel: app.stylePreview, takesViewModel: app.takes)
        .frame(width: 420, height: 640)
}

#Preview("Changed settings") {
    let app = AppViewModel()

    StyleEditorView(viewModel: app.styleEditor, previewViewModel: app.stylePreview, takesViewModel: app.takes)
        .frame(width: 420, height: 1100)
        .onAppear {
            let take = app.styleEditor.style
            app.styleEditor.takeStyle = {
                return take
            }

            app.styleEditor.style.color = "#FF6020"
            app.styleEditor.style.touchSize = 150
            app.styleEditor.style.fillOpacity = 0.8
            app.styleEditor.set(effect: .neon, on: true)
            app.styleEditor.set(effect: .ripple, on: true)
            app.styleEditor.showsAdvanced = true
        }
}
