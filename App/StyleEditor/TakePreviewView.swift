//
//  TakePreviewView.swift
//  TapCap
//
//  Created on 12/20/26.
//

import SwiftUI

/// The selected take playing with its touches drawn live in the current style, and its controls: play or
/// pause, a scrubber, and, in the style panel, a button that pops it out into its own window.
struct TakePreviewView: View {
    let viewModel: TakePreviewViewModel

    /// Pops it out into its own window; nil where it already is in one.
    var popOut: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            self.stage
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black, ignoresSafeAreaEdges: [])

            HStack(spacing: 10) {
                Button {
                    self.viewModel.playOrPause()
                } label: {
                    Image(systemName: self.viewModel.isPlaying ? "pause.fill" : "play.fill")
                        .frame(width: 14)
                }
                .buttonStyle(.borderless)
                .help(self.viewModel.isPlaying ? "Pause" : "Play")

                Slider(value: self.time, in: 0...max(self.viewModel.duration, 0.01))
                    .controlSize(.small)

                Text(Self.format(seconds: self.viewModel.currentTime))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                if let popOut = self.popOut {
                    Button {
                        popOut()
                    } label: {
                        Image(systemName: "arrow.up.forward.square")
                    }
                    .buttonStyle(.borderless)
                    .help("Open in its own window")
                }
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
            Text("Select a take to play it here.")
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

/// The take preview in its own resizable window.
struct TakePreviewWindow: View {
    let viewModel: TakePreviewViewModel

    static let windowID = "take-preview"

    var body: some View {
        TakePreviewView(viewModel: self.viewModel)
            .frame(minWidth: 320, minHeight: 400)
            .navigationTitle(self.viewModel.takeTitle.isEmpty ? "Take" : "Take from \(self.viewModel.takeTitle)")
            .onDisappear {
                self.viewModel.windowClosed()
            }
    }
}
