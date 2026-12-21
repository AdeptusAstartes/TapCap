//
//  PanesView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// The Live Simulator and the player in panes of their own, side by side or stacked, in equal halves, each
/// scaling its video to fit. While a take is rendered again, the player's pane shows its progress.
///
/// Plain SwiftUI stacks, not split views: the window has one split view, the sidebar's. AppKit split views
/// inside it (`HSplitView`, `VSplitView`) were laid out under the sidebar on macOS 26, and fought the window's
/// own sizing.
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
                VStack(spacing: 0) {
                    self.liveSimulatorPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Divider()

                    self.playerPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                HStack(spacing: 0) {
                    self.liveSimulatorPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Divider()

                    self.playerPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private var liveSimulatorPane: some View {
        VStack(spacing: 0) {
            PaneHeader(title: "Live Simulator", detail: self.viewModel.liveSimulator.deviceName) {
                HStack(spacing: 4) {
                    Toggle("Override Status Bar", isOn: self.overridesStatusBar)
                        .toggleStyle(.checkbox)
                        .disabled(self.viewModel.document.file == nil || self.recordingViewModel.isBusy)

                    HelpButton(help: "What overriding the status bar does") {
                        Text("""
                        Replaces the device's real status bar with the kind you see in screenshots and app \
                        previews: a fixed time, full battery and full signal. On an iOS simulator that's 9:41, \
                        the time in Apple's own screenshots, with no carrier name. On an Android emulator it's \
                        12:00 with full Wi-Fi, through Android's demo mode.

                        It changes the simulator or emulator itself, right away, so the Live Simulator shows it \
                        and your takes record it. Only what's drawn changes: the device's real time, battery and \
                        network are untouched, and so is your app.

                        The real status bar comes back when you turn this off, close the project or quit TapCap. \
                        On a simulator whose status bar you've overridden yourself, TapCap leaves yours as it is.

                        It's saved with the project, so tapcap take in Terminal does the same.
                        """)
                        .padding()
                        .frame(width: 340)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }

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

    private var overridesStatusBar: Binding<Bool> {
        return Binding(
            get: {
                return self.viewModel.document.overridesStatusBar
            },
            set: { overrides in
                self.viewModel.document.set(overridesStatusBar: overrides)
            }
        )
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
