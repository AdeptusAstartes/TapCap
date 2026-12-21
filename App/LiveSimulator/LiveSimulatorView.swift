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

    var body: some View {
        VStack(spacing: 0) {
            if self.viewModel.isFollowingTake {
                Label(self.viewModel.followingText, systemImage: "clock.arrow.circlepath")
                    .font(.callout)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.yellow.opacity(0.18))
            }

            if let lateTouchesText = self.viewModel.lateTouchesText {
                HStack(alignment: .top) {
                    Label(lateTouchesText, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    SettingsLink {
                        Text("Settings…")
                    }

                    Button {
                        self.viewModel.dismissLateTouches()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.borderless)
                    .help("Dismiss")
                }
                .padding(10)
                .background(.orange.opacity(0.18))
            }

            if self.viewModel.viewState == .noDevice {
                ContentUnavailableView("No Device Running", systemImage: "iphone.slash",
                                       description: Text("Start an iOS simulator or Android emulator, then choose it from the device menu in the toolbar."))
                    // It only takes the room it needs; the center has to be filled, or it shrinks to fit it.
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        StageBackground()
                    }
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
                .lineLimit(2)

            Spacer()

            if !self.viewModel.isLive {
                Button("Refresh") {
                    Task {
                        await self.viewModel.refreshBackground()
                    }
                }
            }
        }
        .padding(10)
    }

    /// Mouse down, drag and up, passed to the view model as touches.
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
