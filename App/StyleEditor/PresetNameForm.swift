//
//  PresetNameForm.swift
//  TapCap
//
//  Created on 12/22/26.
//

import TapCapCore
import SwiftUI

/// Asks for a preset's name, in a popover: a new one's, or another for one the person has.
struct PresetNameForm: View {
    let viewModel: StyleEditorViewModel

    /// The preset to rename, or nil to save a new one.
    let renamed: CustomPreset?

    @State private var name = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(.stylePresetName, text: self.$name)
                .onSubmit {
                    self.save()
                }

            if let problem = self.viewModel.problem(presetName: self.name, renamed: self.renamed) {
                Text(problem)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()

                Button(.commonCancel) {
                    self.dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(self.renamed == nil ? .stylePresetSaveButton : .stylePresetRenameButton) {
                    self.save()
                }
                .mainButton()
                .disabled(!self.viewModel.isUsable(presetName: self.name, renamed: self.renamed))
            }
        }
        .padding(16)
        .frame(width: 280)
        .onAppear {
            self.name = self.renamed?.name ?? self.viewModel.suggestedPresetName
        }
    }

    private func save() {
        guard self.viewModel.isUsable(presetName: self.name, renamed: self.renamed) else {
            return
        }

        if let renamed = self.renamed {
            self.viewModel.rename(preset: renamed, to: self.name)
        } else {
            self.viewModel.saveNewPreset(name: self.name)
        }

        self.dismiss()
    }
}
