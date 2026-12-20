//
//  ProjectSettingsSheet.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// Sets up a new project or manual recording: its name (manual only), which kind of test to record if
/// there's more than one, its outputs and takes folder. Its file's place is asked last, in a Save panel.
/// From Project Settings…, it moves the file too.
struct ProjectSettingsSheet: View {
    @Bindable var viewModel: ProjectSettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(self.viewModel.title)
                .font(.title3.weight(.semibold))

            if self.viewModel.asksForName {
                TextField("Name", text: self.$viewModel.name, prompt: Text("App Store preview"))
                    .onSubmit {
                        self.viewModel.confirm()
                    }
            }

            if self.viewModel.runners.count > 1 {
                VStack(alignment: .leading, spacing: 4) {
                    Text("What to Record")
                        .font(.headline)

                    Picker("What to Record", selection: self.$viewModel.runner) {
                        ForEach(self.viewModel.runners, id: \.self) { runner in
                            Text(Self.title(runner: runner))
                        }
                    }
                    .pickerStyle(.radioGroup)
                    .labelsHidden()

                    Text("This project has more than one kind of test. Only the kind you choose is listed.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("What Each Take Makes")
                    .font(.headline)

                OutputChoices(chosen: self.$viewModel.outputs)

                Text("You can change this anytime from Outputs in the toolbar.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if !self.viewModel.isNew {
                LocationRow(title: "Project File", url: self.viewModel.locations.settingsFile,
                            explanation: "How touches look, and what's recorded. To share it with your team, keep it in your repository.") {
                    self.viewModel.chooseSettingsFile()
                }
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
                    self.viewModel.confirm()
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
            Text("Takes left in the old folder aren't deleted, but TapCap won't list them anymore.")
        }
        .errorAlert(message: self.$viewModel.errorMessage)
    }

    private static func title(runner: RunnerKind) -> String {
        switch runner {
        case .maestro:
            return "Maestro flows"

        case .xcuitest:
            return "iOS UI tests"

        case .instrumented:
            return "Android UI tests"

        case .manual:
            return "By hand"
        }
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
    ProjectSettingsSheet(viewModel: ProjectSettingsViewModel(purpose: .newProject(URL(fileURLWithPath: "/tmp/HikingApp"), ProjectContents())) { file in
    })
}
