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
                        Text(kind.title)
                            .tag(kind)
                    }
                } label: {
                    MarkedTitle(title: "Style", isMarked: self.viewModel.differences.styleDiffers) {
                        self.viewModel.resetStyle()
                    }
                }

                Picker(selection: self.$viewModel.presetID) {
                    ForEach(self.viewModel.presets) { preset in
                        Text(preset.name)
                            .tag(preset.id)
                    }

                    // Shown only once the style has been changed from every preset: "Trace (Custom)".
                    if self.viewModel.presetID == StyleEditorViewModel.customPresetID {
                        Text(self.viewModel.customPresetTitle)
                            .tag(StyleEditorViewModel.customPresetID)
                    }
                } label: {
                    MarkedTitle(title: "Preset", isMarked: self.viewModel.differences.presetDiffers) {
                        self.viewModel.resetPreset()
                    }
                }

                // Fire burns in fire colors, and Prism in the rainbow's.
                if self.viewModel.style.usesColor {
                    ColorRow(viewModel: self.viewModel)
                }

                SettingSlider(title: "Touch Size", value: self.$viewModel.style.touchSize, range: 30...200, unit: "px",
                              isMarked: self.viewModel.differences.sizeDiffers) {
                    self.viewModel.reset(setting: \.touchSize)
                }
            } header: {
                StyleSectionHeader(viewModel: self.viewModel)
            }

            if !self.viewModel.lightingEffects.isEmpty {
                Section("Lighting Effects") {

                    // A drop-down of checkmarked items: any number can be on.
                    LabeledContent {
                        Menu(self.viewModel.lightingSummary) {
                            ForEach(self.viewModel.lightingEffects, id: \.self) { effect in
                                Toggle(self.viewModel.menuTitle(effect: effect), isOn: self.binding(effect: effect))
                            }
                        }
                        .fixedSize()
                    } label: {
                        MarkedTitle(title: "Lighting", isMarked: self.viewModel.differences.differs(effects: self.viewModel.lightingEffects)) {
                            self.viewModel.reset(effects: self.viewModel.lightingEffects)
                        }
                    }
                }
            }

            if !self.viewModel.distortionEffects.isEmpty {
                Section {
                    Picker(selection: self.$viewModel.distortion) {
                        Text("None")
                            .tag(nil as Effect?)

                        ForEach(self.viewModel.distortionEffects, id: \.self) { effect in
                            Text(self.viewModel.menuTitle(effect: effect))
                                .tag(effect as Effect?)
                        }
                    } label: {
                        MarkedTitle(title: "Distortion", isMarked: self.viewModel.differences.differs(effects: self.viewModel.distortionEffects)) {
                            self.viewModel.reset(effects: self.viewModel.distortionEffects)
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

/// The Style section's title. While the style differs from the selected take's, it says so, with a button that
/// resets everything, in the header's own line, so nothing below it moves.
private struct StyleSectionHeader: View {
    let viewModel: StyleEditorViewModel

    var body: some View {
        HStack {
            Text("Style")

            Spacer()

            if self.viewModel.differences.isDifferent {
                Text("Different from the take")
                    .foregroundStyle(.orange)

                Button("Reset Style") {
                    self.viewModel.resetStyle()
                }
                .buttonStyle(.link)
                .help("Put every setting back to the style the selected take was rendered in.")
            }
        }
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
    let app = AppViewModel()

    StyleEditorView(viewModel: app.styleEditor, previewViewModel: app.stylePreview, takesViewModel: app.takes)
        .frame(width: 420, height: 640)
}
