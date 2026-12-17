//
//  ProjectSettingsSheet.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import SwiftUI

/// Asks where a project's settings file and takes go (and for a manual recording's name).
struct ProjectSettingsSheet: View {
    @Bindable var viewModel: ProjectSettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(self.viewModel.title)
                .font(.title3.weight(.semibold))

            if self.viewModel.asksForName {
                TextField("Name", text: self.$viewModel.name, prompt: Text("App Store preview"))
                    .onSubmit {
                        self.viewModel.save()
                    }
            }

            LocationRow(title: "Settings File", url: self.viewModel.locations.settingsFile,
                        explanation: "How touches look, and what's recorded. To share it with your team, keep it in your repository.") {
                self.viewModel.chooseSettingsFile()
            }

            LocationRow(title: "Takes Folder", url: self.viewModel.locations.takesFolder,
                        explanation: "Where recordings and their videos go.") {
                self.viewModel.chooseTakesFolder()
            }

            HStack {
                Spacer()

                Button("Cancel", role: .cancel) {
                    self.viewModel.cancel()
                }
                .keyboardShortcut(.cancelAction)

                Button(self.viewModel.saveTitle) {
                    self.viewModel.save()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!self.viewModel.canSave)
            }
        }
        .padding(24)
        .frame(width: 520)
        .confirmationDialog(self.viewModel.takeCount == 1 ? "Move the take there too?" : "Move the \(self.viewModel.takeCount) takes there too?",
                            isPresented: self.$viewModel.isAskingToMoveTakes) {
            Button("Move") {
                self.viewModel.change(movingTakes: true)
            }

            Button("Leave Them") {
                self.viewModel.change(movingTakes: false)
            }

            Button("Cancel", role: .cancel) {
            }
        } message: {
            Text("Takes left in the old folder aren't deleted, but Adept won't list them anymore.")
        }
        .errorAlert(message: self.$viewModel.errorMessage)
    }
}

/// Where something goes, with a button to change it.
private struct LocationRow: View {
    let title: String
    let url: URL
    let explanation: String
    let choose: () -> Void

    private var path: String {
        return NSString(string: self.url.path).abbreviatingWithTildeInPath
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(self.title)
                .font(.headline)

            HStack {
                Text(self.path)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .help(self.url.path)

                Spacer()

                Button("Change…") {
                    self.choose()
                }
            }

            Text(self.explanation)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview("New project") {
    ProjectSettingsSheet(viewModel: ProjectSettingsViewModel(purpose: .newProject(URL(fileURLWithPath: "/tmp/HikingApp"))) { file in
    })
}
