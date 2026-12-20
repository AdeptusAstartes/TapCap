//
//  RecordTakeButton.swift
//  TapCap
//
//  Created on 12/18/26.
//

import SwiftUI

/// The window's main action, in the toolbar on its own: Record Take, with a red record mark, or Stop during a
/// take.
struct RecordTakeButton: View {
    let recordingViewModel: RecordingViewModel

    /// Whether a device is chosen, to say why recording can't start yet.
    let hasDevice: Bool

    var body: some View {
        if case .taking = self.recordingViewModel.viewState {
            Button {
                self.recordingViewModel.stopTake()
            } label: {
                Label("Stop", systemImage: "stop.fill")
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
                Label {
                    Text("Record Take")
                } icon: {
                    Image(systemName: "record.circle")
                        .foregroundStyle(self.recordingViewModel.canTake ? .red : .secondary)
                }
                .labelStyle(.titleAndIcon)
            }
            .disabled(!self.recordingViewModel.canTake)
            .help(self.hasDevice ? "Record it and draw its touches" : "Start a simulator or emulator to record")
        }
    }
}
