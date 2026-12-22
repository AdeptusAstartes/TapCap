//
//  PresetRow.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import SwiftUI

/// The Preset menu, with the built-in presets and the person's own, and what can be done with the one picked if it's
/// theirs.
struct PresetRow: View {
    @Bindable var viewModel: StyleEditorViewModel

    var body: some View {
        SettingRow(title: .stylePreset, isChanged: self.viewModel.differences.presetDiffers) {
            self.viewModel.resetPreset()
        } control: {
            self.picker

            if let preset = self.viewModel.customPreset {
                PresetActionsMenu(viewModel: self.viewModel, preset: preset)
            }
        }
    }

    private var picker: some View {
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

            if !self.viewModel.shownCustomPresets.isEmpty {
                Section(.stylePresetMine) {
                    ForEach(self.viewModel.shownCustomPresets, id: \.id) { preset in
                        Text(preset.name)
                            .tag(preset.id as String?)
                    }
                }
            }
        }
        .labelsHidden()
        .fixedSize()
    }

    private func items(presets: [any StylePreset]) -> some View {
        ForEach(presets, id: \.id) { preset in
            Text(.core(name: preset.name))
                .tag(preset.id as String?)
        }
    }
}

/// The "…" beside the Preset menu, for one of the person's own presets.
private struct PresetActionsMenu: View {
    let viewModel: StyleEditorViewModel
    let preset: CustomPreset

    @State private var isRenaming = false
    @State private var isDeleting = false

    var body: some View {
        Menu {
            Button(.stylePresetRename) {
                self.isRenaming = true
            }

            Button(.stylePresetDelete) {
                self.isDeleting = true
            }

            Divider()

            Button(.takeShowInFinder) {
                self.viewModel.showInFinder(preset: self.preset)
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(.stylePresetActions)
        .accessibilityLabel(.stylePresetActions)
        .popover(isPresented: self.$isRenaming, arrowEdge: .bottom) {
            PresetNameForm(viewModel: self.viewModel, renamed: self.preset)
        }
        .confirmationDialog(.stylePresetDeleteTitle(preset: self.preset.name), isPresented: self.$isDeleting) {
            Button(.stylePresetDeleteButton, role: .destructive) {
                self.viewModel.delete(preset: self.preset)
            }
        } message: {
            Text(.stylePresetDeleteMessage)
        }
    }
}

#Preview("Preset row") {
    let app = AppViewModel()

    Form {
        PresetRow(viewModel: app.styleEditor)
    }
    .formStyle(.grouped)
    .frame(width: 420, height: 120)
}
