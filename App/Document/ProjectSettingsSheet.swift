//
//  ProjectSettingsSheet.swift
//  TapCap
//
//  Created on 12/17/26.
//

import TapCapCore
import SwiftUI

/// Sets up a new project or manual recording: its name (manual only), which kind of test to record if
/// there's more than one, its outputs, and takes folder. Its file's place is asked last, in a Save panel.
/// From Project Settings…, it moves the file too.
struct ProjectSettingsSheet: View {
    @Bindable var viewModel: ProjectSettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(self.viewModel.title)
                .font(.brandHeadline)

            if self.viewModel.asksForName {
                TextField(.projectName, text: self.$viewModel.name, prompt: Text(.projectNameExample))
                    .onSubmit {
                        self.viewModel.confirm()
                    }
            }

            if self.viewModel.runners.count > 1 {
                VStack(alignment: .leading, spacing: 4) {
                    Text(.projectWhatToRecord)
                        .font(.headline)

                    Picker(.projectWhatToRecord, selection: self.$viewModel.runner) {
                        ForEach(self.viewModel.runners, id: \.self) { runner in
                            Text(Self.title(runner: runner))
                        }
                    }
                    .pickerStyle(.radioGroup)
                    .tint(.raspberry)
                    .labelsHidden()

                    Text(.projectWhatToRecordExplanation)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(.projectOutputs)
                    .font(.headline)

                OutputChoices(chosen: self.$viewModel.outputs, platforms: self.viewModel.runner.platforms, platform: nil)

                Text(.projectOutputsExplanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if self.viewModel.asksWhereToStart {
                VStack(alignment: .leading, spacing: 4) {
                    Toggle(.projectStartWhenOpen, isOn: self.$viewModel.startsWhenAppIsOpen)

                    Text(.projectStartWhenOpenExplanation)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !self.viewModel.isNew {
                LocationRow(title: .projectFile, url: self.viewModel.locations.settingsFile,
                            explanation: .projectFileExplanation) {
                    self.viewModel.chooseSettingsFile()
                }
            }

            LocationRow(title: .projectTakesFolder, url: self.viewModel.locations.takesFolder,
                        explanation: .projectTakesFolderExplanation) {
                self.viewModel.chooseTakesFolder()
            }

            HStack {
                Spacer()

                Button(.commonCancel, role: .cancel) {
                    self.viewModel.cancel()
                }
                .keyboardShortcut(.cancelAction)

                Button(self.viewModel.saveTitle) {
                    self.viewModel.confirm()
                }
                .keyboardShortcut(.defaultAction)
                .mainButton()
                .disabled(!self.viewModel.canSave)
            }
        }
        .padding(24)
        .frame(width: 520)
        .confirmationDialog(.projectMoveTakesTitle(count: self.viewModel.takeCount),
                            isPresented: self.$viewModel.isAskingToMoveTakes) {
            Button(.projectMoveTakesMove) {
                self.viewModel.change(movingTakes: true)
            }

            Button(.projectMoveTakesLeave) {
                self.viewModel.change(movingTakes: false)
            }

            Button(.commonCancel, role: .cancel) {
            }
        } message: {
            Text(.projectMoveTakesMessage)
        }
        .errorAlert(message: self.$viewModel.errorMessage)
    }

    private static func title(runner: RunnerKind) -> LocalizedStringResource {
        switch runner {
        case .maestro:
            return .projectRunnerMaestro

        case .xcuitest:
            return .projectRunnerXcuitest

        case .instrumented:
            return .projectRunnerInstrumented

        case .manual:
            return .projectRunnerManual
        }
    }
}

/// Where something goes, with a button to change it.
private struct LocationRow: View {
    let title: LocalizedStringResource
    let url: URL
    let explanation: LocalizedStringResource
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

                Button(.projectChange) {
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

#Preview("Project settings") {
    ProjectSettingsSheet(viewModel: ProjectSettingsViewModel(purpose: .change(TapCapFile(url: URL(fileURLWithPath: "/tmp/HikingApp.tapcap"),
                                                                                        settings: TapCapSettings()), ProjectContents())) { file in
    })
}

#Preview("New project") {
    ProjectSettingsSheet(viewModel: ProjectSettingsViewModel(purpose: .newProject(URL(fileURLWithPath: "/tmp/HikingApp"), ProjectContents())) { file in
    })
}
