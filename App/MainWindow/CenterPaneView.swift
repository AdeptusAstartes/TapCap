//
//  CenterPaneView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// What the center shows, picked in the middle of its header (`CenterModePicker`), one at a time under a header
/// that says what it's showing (the switcher already says which it is) with its own controls: the
/// device, live; the selected take's rendered video, in a plain video player; or the take previewed in the
/// current style. While a take is rendered again, its progress shows in place of the video. Any of them can be
/// picked at any time: when there's nothing to show yet, it says what to do.
struct CenterPaneView: View {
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

    var body: some View {
        switch self.layoutViewModel.mode {
        case .device:
            self.devicePane

        case .rendered:
            self.renderedPane

        case .preview:
            self.previewPane
        }
    }

    private var devicePane: some View {
        VStack(spacing: 0) {
            PaneHeader(title: self.viewModel.liveSimulator.deviceName) {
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

                        It changes the simulator or emulator itself, right away, so TapCap shows it live \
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

    private var renderedPane: some View {
        VStack(spacing: 0) {
            PaneHeader(title: self.takesViewModel.playingDescription) {
                self.renderButton
            }

            self.player
        }
    }

    private var previewPane: some View {
        VStack(spacing: 0) {
            PaneHeader(title: self.takesViewModel.previewDescription) {
                self.renderButton
            }

            self.preview
        }
    }

    @ViewBuilder
    private var preview: some View {
        if self.takesViewModel.playingID == nil {
            ContentUnavailableView("No Take Selected", systemImage: "film",
                                   description: Text("Select a take, then change the style in the style panel to see it on the take before rendering."))
                // It only takes the room it needs; the center has to be filled, or it shrinks to fit it.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    StageBackground()
                }
        } else if !self.takesViewModel.hasStyleChanges {
            ContentUnavailableView("No Style Changes", systemImage: "slider.horizontal.3",
                                   description: Text("This take is in the style it was rendered in, so it would look the same as Rendered. Change something in the style panel to see it here."))
                // It only takes the room it needs; the center has to be filled, or it shrinks to fit it.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    StageBackground()
                }
        } else {
            TakePreviewView(viewModel: self.viewModel.takePreview)
        }
    }

    private var renderButton: some View {
        Button {
            self.takesViewModel.render()
        } label: {
            Label("Re-render", systemImage: "arrow.clockwise")
        }
        .disabled(!self.takesViewModel.canRender)
        .help("Render this take's touch overlay and combined video again, in the current style")
    }

    @ViewBuilder
    private var player: some View {
        if self.recordingViewModel.viewState == .rendering {
            RenderProgressView(viewModel: self.recordingViewModel)
        } else if self.takesViewModel.playingID != nil {
            PlaybackView(viewModel: self.viewModel.playback, takesViewModel: self.takesViewModel)
        } else {
            ContentUnavailableView("No Take Selected", systemImage: "film",
                                   description: Text("Select a take in the sidebar to play its rendered video."))
                // It only takes the room it needs; the center has to be filled, or it shrinks to fit it.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    StageBackground()
                }
        }
    }
}
