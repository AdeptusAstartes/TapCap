//
//  RecordBar.swift
//  Adept
//
//  Created on 12/17/26.
//

import AdeptCore
import SwiftUI

/// What Record Take will do, as a sentence: "Record <flow> on [simulator]  ● Record Take". The
/// flow is chosen in the sidebar.
struct RecordBar: View {
    let documentViewModel: DocumentViewModel
    @Bindable var devicesViewModel: DevicesViewModel
    let recordingViewModel: RecordingViewModel

    var body: some View {
        HStack(spacing: 10) {
            Text("Record")
                .foregroundStyle(.secondary)

            // The flow or UI test is picked in the sidebar; this only says which one will run.
            Text(self.documentViewModel.file?.targetName ?? "")
                .fontWeight(.semibold)
                .help(self.documentViewModel.file.map(Self.description(file:)) ?? "")

            Text("on")
                .foregroundStyle(.secondary)

            Picker("Device", selection: self.$devicesViewModel.selectedID) {
                if self.devicesViewModel.devices.isEmpty {
                    Text("No \(DevicePlatform.deviceKinds(of: self.devicesViewModel.platforms)) running")
                        .tag(String?.none)
                }

                ForEach(self.devicesViewModel.devices, id: \.id) { device in
                    Text(device.name)
                        .tag(Optional(device.id))
                }
            }
            .labelsHidden()
            .fixedSize()
            .disabled(self.recordingViewModel.isBusy)
            .help("The simulator or emulator to record")

            if case .taking = self.recordingViewModel.viewState {
                Button {
                    self.recordingViewModel.stopTake()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                        .frame(minWidth: 110)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!self.recordingViewModel.canStop)
                .help("Stop the take and keep what was recorded")
            } else {
                Button {
                    Task {
                        await self.recordingViewModel.startTake()
                    }
                } label: {
                    Label("Record Take", systemImage: "record.circle")
                        .frame(minWidth: 110)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(!self.recordingViewModel.canTake)
                .help(self.devicesViewModel.selectedID == nil ? "Start a simulator or emulator to record" : "Record it and draw its touches")
            }
        }
        .font(.title3)
        .controlSize(.large)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
    }

    // The flow's path, or the UI test and its project.
    private static func description(file: AdeptFile) -> String {
        switch file.settings.runner {
        case .maestro:
            return file.flowURL.path

        case .xcuitest:
            return "\(file.settings.test) in \(file.projectURL.lastPathComponent)"

        case .instrumented:
            return "\(file.settings.test) in \(file.settings.module), \(file.settings.variant)"

        case .manual:
            return "Touches made by hand"
        }
    }
}

#Preview("Record bar") {
    let viewModel = AppViewModel()

    RecordBar(documentViewModel: viewModel.document, devicesViewModel: viewModel.devices, recordingViewModel: viewModel.recording)
        .frame(width: 700)
}
