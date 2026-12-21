//
//  TakePreviewView.swift
//  TapCap
//
//  Created on 12/20/26.
//

import SwiftUI

/// The selected take playing with its touches drawn live in the current style, scaled to fit, with play or
/// pause and a scrubber under it.
struct TakePreviewView: View {
    let viewModel: TakePreviewViewModel

    var body: some View {
        VStack(spacing: 0) {
            self.stage
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    StageBackground()
                }

            HStack(spacing: 10) {
                Button {
                    self.viewModel.playOrPause()
                } label: {
                    Image(systemName: self.viewModel.isPlaying ? "pause.fill" : "play.fill")
                        .frame(width: 14)
                }
                .buttonStyle(.borderless)
                .help(self.viewModel.isPlaying ? .takePause : .takePlay)

                Slider(value: self.time, in: 0...max(self.viewModel.duration, 0.01))
                    .controlSize(.small)
                    .tint(.raspberry)

                Text(Self.format(seconds: self.viewModel.currentTime))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .disabled(self.viewModel.viewState != .ready)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .onAppear {
            self.viewModel.show()
        }
        .onDisappear {
            self.viewModel.hide()
        }
    }

    @ViewBuilder
    private var stage: some View {
        switch self.viewModel.viewState {
        case .noTake:
            Text(.previewNoTake)
                .foregroundStyle(.secondary)

        case .loading:
            ProgressView()
                .controlSize(.small)

        case .ready:
            MetalView(source: self.viewModel)
                .aspectRatio(self.viewModel.videoSize, contentMode: .fit)

        case .failed(let message):
            Text(message)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
        }
    }

    /// The scrubber: where playback is, and dragging it moves there.
    private var time: Binding<Double> {
        return Binding(
            get: {
                return self.viewModel.currentTime
            },
            set: { seconds in
                self.viewModel.seek(to: seconds)
            }
        )
    }

    private static func format(seconds: Double) -> String {
        let whole = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }
}

