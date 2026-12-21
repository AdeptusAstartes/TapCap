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
                    Toggle(.statusBarOverride, isOn: self.overridesStatusBar)
                        .toggleStyle(.checkbox)
                        .tint(.raspberry)
                        .disabled(self.viewModel.document.file == nil || self.recordingViewModel.isBusy)

                    HelpButton(help: .statusBarOverrideHelp) {
                        Text(.statusBarOverrideExplanation)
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
            ContentUnavailableView(.centerNoTakeTitle, systemImage: "film",
                                   description: Text(.centerNoTakePreview))
                // It only takes the room it needs; the center has to be filled, or it shrinks to fit it.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    StageBackground()
                }
        } else if !self.takesViewModel.hasStyleChanges {
            ContentUnavailableView(.centerNoChangesTitle, systemImage: "slider.horizontal.3",
                                   description: Text(.centerNoChangesMessage))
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
            Label(.takeRerender, systemImage: "arrow.clockwise")
        }
        .disabled(!self.takesViewModel.canRender)
        .help(.takeRerenderHelp)
    }

    @ViewBuilder
    private var player: some View {
        if self.recordingViewModel.viewState == .rendering {
            RenderProgressView(viewModel: self.recordingViewModel)
        } else if self.takesViewModel.playingID != nil {
            PlaybackView(viewModel: self.viewModel.playback, takesViewModel: self.takesViewModel)
        } else {
            ContentUnavailableView(.centerNoTakeTitle, systemImage: "film",
                                   description: Text(.centerNoTakeRendered))
                // It only takes the room it needs; the center has to be filled, or it shrinks to fit it.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    StageBackground()
                }
        }
    }
}
