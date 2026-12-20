//
//  StartView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// What the window shows with nothing open: a way to open something, and what was open recently.
struct StartView: View {
    let documentViewModel: DocumentViewModel

    var body: some View {
        VStack(spacing: 20) {
            Text("Record touches in a simulator or emulator")
                .font(.title2.weight(.semibold))

            HStack(alignment: .top, spacing: 16) {
                StartChoice(title: "Record a Flow or Test", systemImage: "folder",
                            text: "Choose the folder with your Maestro flows (the one Maestro Studio opens), a single flow, or your Xcode or Android project.",
                            button: "New Project…") {
                    self.documentViewModel.chooseNewProject()
                }

                StartChoice(title: "Record by Hand", systemImage: "hand.tap",
                            text: "Use the simulator or emulator yourself while TapCap records your touches.",
                            button: "New Manual Recording…") {
                    self.documentViewModel.newManualRecording()
                }
            }
            .frame(maxWidth: 620)

            // As tall as the taller card needs, not as tall as the window.
            .fixedSize(horizontal: false, vertical: true)

            Button("Open an Existing Project…") {
                self.documentViewModel.chooseExistingProject()
            }
            .buttonStyle(.link)

            Text("You can also drop a project's TapCap file onto this window, or a folder, Xcode project or flow to make a new one.")
                .font(.callout)
                .foregroundStyle(.secondary)

            if !self.documentViewModel.recentPlaces.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Recent Projects")
                        .font(.headline)
                        .foregroundStyle(.secondary)

                    ForEach(self.documentViewModel.recentPlaces, id: \.self) { place in
                        Button {
                            self.documentViewModel.open(url: place)
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(place.lastPathComponent)

                                Text(place.deletingLastPathComponent().path)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.head)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: 400)
                .padding(.top, 8)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// One way to start, on the start screen: a title, a line about it, and its button.
private struct StartChoice: View {
    let title: String
    let systemImage: String
    let text: String
    let button: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: self.systemImage)
                .font(.system(size: 32))
                .foregroundStyle(.secondary)
                .frame(height: 40)

            Text(self.title)
                .font(.headline)

            Text(self.text)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxHeight: .infinity, alignment: .top)

            Button {
                self.action()
            } label: {
                Text(self.button)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}

#Preview("Start") {
    StartView(documentViewModel: DocumentViewModel(editor: StyleEditorViewModel()))
        .frame(width: 700, height: 600)
}
