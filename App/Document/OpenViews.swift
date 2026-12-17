//
//  OpenViews.swift
//  Adept
//
//  Created on 12/16/26.
//

import SwiftUI

/// The recent places, for File ▸ Open Recent.
struct RecentPlacesItems: View {
    let documentViewModel: DocumentViewModel

    var body: some View {
        if !self.documentViewModel.recentPlaces.isEmpty {
            ForEach(self.documentViewModel.recentPlaces, id: \.self) { place in
                Button(place.lastPathComponent) {
                    self.documentViewModel.open(url: place)
                }
            }

            Divider()

            Button("Clear Recents") {
                self.documentViewModel.clearRecentPlaces()
            }
        }
    }
}

/// What the window shows with nothing open: a way to open something, and what was open recently.
struct StartView: View {
    let documentViewModel: DocumentViewModel

    var body: some View {
        VStack(spacing: 20) {
            Text("Record touches in the Simulator")
                .font(.title2.weight(.semibold))

            HStack(alignment: .top, spacing: 16) {
                StartChoice(title: "Record a Flow or UI Test", systemImage: "folder",
                            text: "Open the folder with your Maestro flows (the one Maestro Studio opens) or your Xcode project.",
                            button: "Open Project…") {
                    self.documentViewModel.chooseProject()
                }

                StartChoice(title: "Record by Hand", systemImage: "hand.tap",
                            text: "Use the Simulator yourself while Adept records your touches.",
                            button: "New Manual Recording…") {
                    self.documentViewModel.newManualRecording()
                }
            }
            .frame(maxWidth: 620)

            Text("You can also drop a folder, project, flow or Adept file onto this window.")
                .font(.callout)
                .foregroundStyle(.secondary)

            Button("Open a Single Flow or Adept File…") {
                self.documentViewModel.chooseFile()
            }
            .buttonStyle(.link)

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

#Preview("Start") {
    StartView(documentViewModel: DocumentViewModel(editor: StyleEditorViewModel()))
        .frame(width: 700, height: 600)
}
