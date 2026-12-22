//
//  SavePresetBar.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import SwiftUI

/// Saves a changed style as a preset. It's pinned under the settings, so it's in view wherever they're scrolled to,
/// and shows only once there's something to save.
struct SavePresetBar: View {
    let viewModel: StyleEditorViewModel

    @State private var isNaming = false

    var body: some View {
        HStack {
            Spacer()

            // Built-in presets can't be changed.
            if let preset = self.viewModel.customPreset {
                self.updateButton(preset: preset)
            }

            Button(.stylePresetSaveNew) {
                self.isNaming = true
            }
            .fixedSize()
            .popover(isPresented: self.$isNaming, arrowEdge: .top) {
                PresetNameForm(viewModel: self.viewModel, renamed: nil)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    /// Names the preset it changes, if there's room.
    private func updateButton(preset: CustomPreset) -> some View {
        ViewThatFits(in: .horizontal) {
            Button(.stylePresetUpdateNamed(preset: preset.name)) {
                self.viewModel.updatePreset()
            }

            Button(.stylePresetUpdate) {
                self.viewModel.updatePreset()
            }
        }
    }
}

#Preview("Save bar") {
    let app = AppViewModel()

    SavePresetBar(viewModel: app.styleEditor)
        .frame(width: 420)
}
