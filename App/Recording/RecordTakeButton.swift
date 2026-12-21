//
//  RecordTakeButton.swift
//  TapCap
//
//  Created on 12/18/26.
//

import SwiftUI

/// The window's main action, in the toolbar on its own: Record Take, or Stop during a take, with a red stop
/// mark: red is kept for what stops a recording.
struct RecordTakeButton: View {
    let recordingViewModel: RecordingViewModel

    /// Whether a device is chosen, to say why recording can't start yet.
    let hasDevice: Bool

    var body: some View {
        if case .taking = self.recordingViewModel.viewState {
            Button {
                self.recordingViewModel.stopTake()
            } label: {
                Label {
                    Text("Stop")
                } icon: {
                    Image(systemName: "stop.fill")
                        .foregroundStyle(self.recordingViewModel.canStop ? .red : .secondary)
                }
                .labelStyle(.titleAndIcon)
            }
            .disabled(!self.recordingViewModel.canStop)
            .help("Stop the take and keep what was recorded")
        } else {
            Button {
                Task {
                    await self.recordingViewModel.startTake()
                }
            } label: {
                Label("Record Take", systemImage: "record.circle")
                    .labelStyle(.titleAndIcon)
            }
            .disabled(!self.recordingViewModel.canTake)
            .help(self.hasDevice ? "Record it and draw its touches" : "Start a simulator or emulator to record")
        }
    }
}
