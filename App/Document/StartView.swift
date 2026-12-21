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
            Text(.startTitle)
                .font(.title2.weight(.semibold))

            HStack(alignment: .top, spacing: 16) {
                StartChoice(title: .startTestTitle, systemImage: "folder",
                            text: .startTestDescription,
                            button: .commonNewProject) {
                    self.documentViewModel.chooseNewProject()
                }

                StartChoice(title: .startManualTitle, systemImage: "hand.tap",
                            text: .startManualDescription,
                            button: .commonNewManualRecording) {
                    self.documentViewModel.newManualRecording()
                }
            }
            .frame(maxWidth: 620)

            // As tall as the taller card needs, not as tall as the window.
            .fixedSize(horizontal: false, vertical: true)

            Button(.startOpenExisting) {
                self.documentViewModel.chooseExistingProject()
            }
            .buttonStyle(.link)

            Text(.startDropHint)
                .font(.callout)
                .foregroundStyle(.secondary)

            if !self.documentViewModel.recentPlaces.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(.startRecentProjects)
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
    let title: LocalizedStringResource
    let systemImage: String
    let text: LocalizedStringResource
    let button: LocalizedStringResource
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
