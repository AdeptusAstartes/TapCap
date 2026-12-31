//
//  LiveSimulatorView.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import CoreVideo
import SwiftUI

/// The simulator's screen with touches drawn over it, what to know about it during a take, and a
/// status bar.
struct LiveSimulatorView: View {
    @Bindable var viewModel: LiveSimulatorViewModel

    /// Says when a take is about to start, or a preview is paused.
    let recordingViewModel: RecordingViewModel

    var body: some View {
        VStack(spacing: 0) {
            if let lateTouchesText = self.viewModel.lateTouchesText {
                HStack(alignment: .top) {
                    Label(lateTouchesText, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    SettingsLink {
                        Text(.commonSettings)
                    }

                    Button {
                        self.viewModel.dismissLateTouches()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                    .help(.liveDismiss)
                }
                .padding(10)
                .background(.orange.opacity(0.18))
            }

            if self.viewModel.viewState == .noDevice {
                EmptyStage(title: .liveNoDeviceTitle, systemImage: "iphone.slash", message: .liveNoDeviceMessage)
            } else {
                self.stage
            }
        }
    }

    /// The screen with touches drawn over it, and a status line under it.
    @ViewBuilder
    private var stage: some View {
        ZStack {
            StageBackground()

            if let background = self.viewModel.background {
                let aspect = CGFloat(CVPixelBufferGetWidth(background)) / CGFloat(CVPixelBufferGetHeight(background))

                GeometryReader { geometry in
                    ZStack {
                        MetalView(source: self.viewModel)

                        // Takes the mouse, so the Metal view underneath can't swallow it.
                        Color.clear
                            .contentShape(Rectangle())
                            .gesture(self.pressGesture(viewSize: geometry.size))
                    }
                }
                .overlay {
                    if let text = self.recordingViewModel.waitingText {

                        // Paused, it's light enough to still see where.
                        WaitingView(text: text, darkness: self.recordingViewModel.isPaused ? 0.4 : 0.7)
                    }
                }
                .aspectRatio(aspect, contentMode: .fit)
                .padding(16)
            } else if self.viewModel.viewState == .loading {
                ProgressView()
            }
        }

        HStack {
            Text(self.viewModel.statusText)
                .font(.callout)
                .foregroundStyle(.secondary)
                // The same height whatever it says, so the screen above it stays put.
                .lineLimit(2, reservesSpace: true)

            Spacer()

            if !self.viewModel.isLive {
                Button(.liveRefresh) {
                    Task {
                        await self.viewModel.refreshBackground()
                    }
                }
            }
        }
        .padding(10)
    }

    /// Mouse down, drag, and up, passed to the view model as touches.
    private func pressGesture(viewSize: CGSize) -> some Gesture {
        return DragGesture(minimumDistance: 0)
            .onChanged { value in
                self.viewModel.pressChanged(start: value.startLocation, current: value.location, viewSize: viewSize)
            }
            .onEnded { value in
                self.viewModel.pressEnded(at: value.location, viewSize: viewSize)
            }
    }
}
