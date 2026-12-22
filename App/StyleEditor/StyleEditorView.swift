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
                // The panel's main choice, so its title and its menu are larger than what's under them.
                HStack {
                    MarkedTitle(title: .styleTitle, isMarked: self.viewModel.differences.styleDiffers) {
                        self.viewModel.resetStyle()
                    }

                    Spacer()

                    self.styleMenu
                }
                .font(.title2.weight(.semibold))

                Picker(selection: self.$viewModel.presetID) {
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
                } label: {
                    MarkedTitle(title: .stylePreset, isMarked: self.viewModel.differences.presetDiffers) {
                        self.viewModel.resetPreset()
                    }

                    // Indented under Style, since each style has its own presets.
                    .padding(.leading, 16)
                }
            }

            // These stay as they are whichever style and preset are picked.
            Section {

                // Fire burns in fire colors, and Prism in the rainbow's.
                if self.viewModel.style.usesColor {
                    ColorRow(viewModel: self.viewModel)
                }

                SettingSlider(title: .styleTouchSize, value: self.$viewModel.style.touchSize, range: 30...200, unit: "px",
                              isMarked: self.viewModel.differences.sizeDiffers) {
                    self.viewModel.reset(setting: \.touchSize)
                }
            }

            if !self.viewModel.lightingEffects.isEmpty {
                Section(.styleLightingTitle) {

                    // Any number can be on.
                    LabeledContent {
                        LightingEffectsButton(viewModel: self.viewModel)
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

    /// The styles. A menu with a label of its own, because macOS draws a picker's text at one size.
    private var styleMenu: some View {
        Menu {
            Picker(.styleTitle, selection: self.styleSelection) {
                ForEach(IndicatorKind.allCases, id: \.self) { kind in
                    Text(kind.localizedTitle)
                        .tag(kind)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 12) {
                Text(self.viewModel.kind.localizedTitle)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.callout.weight(.bold))
                    .frame(width: 26, height: 26)
                    .background(.quaternary, in: .circle)
            }
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(.styleTitle)
        .accessibilityValue(self.viewModel.kind.localizedTitle)
    }

    /// The Preset menu's items for some presets.
    private func items(presets: [StylePreset]) -> some View {
        ForEach(presets) { preset in
            Text(.core(name: preset.name))
                .tag(preset.id)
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
