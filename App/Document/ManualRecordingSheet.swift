//
//  ManualRecordingSheet.swift
//  Adept
//
//  Created on 12/17/26.
//

import SwiftUI

/// Asks for a new manual recording's name.
struct ManualRecordingSheet: View {
    let documentViewModel: DocumentViewModel
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New Manual Recording")
                .font(.headline)

            TextField("Name", text: self.$name, prompt: Text("App Store preview"))
                .onSubmit {
                    self.documentViewModel.createManualRecording(name: self.name)
                }

            Text("Saved in ~/Movies/Adept/\(self.name.isEmpty ? "<name>" : self.name), with its takes.")
                .font(.callout)
                .foregroundStyle(.secondary)

            HStack {
                Spacer()

                Button("Cancel", role: .cancel) {
                    self.documentViewModel.isNamingManualRecording = false
                }
                .keyboardShortcut(.cancelAction)

                Button("Create") {
                    self.documentViewModel.createManualRecording(name: self.name)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(self.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}
