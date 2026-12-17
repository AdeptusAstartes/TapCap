//
//  PanesView.swift
//  Adept
//
//  Created on 12/17/26.
//

import SwiftUI

/// The Live Simulator and the player in panes of their own, side by side or stacked, each
/// scaling its video to fit. Each layout remembers where its divider was. While a take is rendered again, the player's pane shows its progress.
struct PanesView: View {
    let viewModel: AppViewModel

    private var layoutViewModel: CenterLayoutViewModel {
        return self.viewModel.centerLayout
    }

    private var recordingViewModel: RecordingViewModel {
        return self.viewModel.recording
    }

    private var takesViewModel: TakesViewModel {
        return self.viewModel.takes
    }

    // A render in progress always shows; otherwise the player, if it's showing.
    private var showsPlayer: Bool {
        return self.recordingViewModel.viewState == .rendering || self.layoutViewModel.isPlayerShown
    }

    var body: some View {
        VStack(spacing: 0) {
            if !self.showsPlayer {
                self.liveSimulatorPane
            } else if self.layoutViewModel.isStacked {
                VSplitView {
                    self.liveSimulatorPane
                        .frame(minHeight: 200)
                        .rememberedSplitPosition(name: "PanesStacked")

                    self.playerPane
                        .frame(minHeight: 200)
                }
            } else {
                HSplitView {
                    self.liveSimulatorPane
                        .frame(minWidth: 190)
                        .rememberedSplitPosition(name: "PanesSideBySide")

                    self.playerPane
                        .frame(minWidth: 190)
                }
            }
        }
    }

    private var liveSimulatorPane: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Live Simulator", detail: self.viewModel.liveSimulator.deviceName) {
                if !self.showsPlayer {
                    Button {
                        self.layoutViewModel.togglePlayer()
                    } label: {
                        Label("Show Player", systemImage: "play.rectangle")
                    }
                    .help("Show the player beside the Live Simulator")
                }
            }

            LiveSimulatorView(viewModel: self.viewModel.liveSimulator)
        }
    }

    private var playerPane: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Player", detail: self.takesViewModel.playingDescription) {
                Button {
                    self.takesViewModel.render()
                } label: {
                    Label("Re-render", systemImage: "arrow.clockwise")
                }
                .disabled(!self.takesViewModel.canRender)
                .help("Render this take's touch overlay and combined video again, in the current style")

                Button {
                    self.layoutViewModel.toggleStacked()
                } label: {
                    Label(self.layoutViewModel.isStacked ? "Side by Side" : "Stacked",
                          systemImage: self.layoutViewModel.isStacked ? "rectangle.split.2x1" : "rectangle.split.1x2")
                        .labelStyle(.iconOnly)
                }
                .help(self.layoutViewModel.isStacked ? "Put the player beside the Live Simulator" : "Put the player under the Live Simulator (for landscape videos)")

                Button {
                    self.layoutViewModel.togglePlayer()
                } label: {
                    Label("Hide Player", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                }
                .disabled(self.recordingViewModel.viewState == .rendering)
                .help("Hide the player, so the Live Simulator gets the whole center")
            }

            self.player
        }
    }

    @ViewBuilder
    private var player: some View {
        if self.recordingViewModel.viewState == .rendering {
            RenderProgressView(viewModel: self.recordingViewModel)
        } else if self.takesViewModel.playingID != nil {
            PlaybackView(viewModel: self.viewModel.playback, takesViewModel: self.takesViewModel)
        } else {
            Text("Select a take to play it.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
