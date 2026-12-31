//
//  RecordTakeButton.swift
//  TapCap
//
//  Created on 12/18/26.
//

import SwiftUI

/// The window's main action, in the toolbar on its own: Record Take, which turns into Stop Take during a take.
struct RecordTakeButton: View {
    let recordingViewModel: RecordingViewModel

    /// Whether a device is chosen, to say why recording can't start yet.
    let hasDevice: Bool

    var body: some View {
        // One button throughout, so it changes into the other instead of being replaced.
        Button {
            if self.isTaking {
                self.recordingViewModel.stopTake()
            } else {
                Task {
                    await self.recordingViewModel.startTake()
                }
            }
        } label: {
            TakeButtonLabel(title: self.isTaking ? .recordStopTake : .recordTake, systemImage: self.isTaking ? "stop.fill" : "record.circle",
                            isStop: self.isTaking)
        }
        .disabled(self.isTaking ? !self.recordingViewModel.canStop : !self.recordingViewModel.canTake)
        .help(self.explanation)
        .takeButtonCapsule()
        .animation(.smooth, value: self.isTaking)
    }

    private var isTaking: Bool {
        return self.recordingViewModel.isTaking
    }

    private var explanation: LocalizedStringResource {
        if self.isTaking {
            return .recordStopHelp
        }

        return self.hasDevice ? .recordTakeHelp : .recordTakeNoDevice
    }
}

/// Beside Record Take: runs the flow or test with its touches drawn live, without recording it. During a preview it
/// splits into Pause and Stop.
struct PreviewTakeButton: View {
    let recordingViewModel: RecordingViewModel

    /// Whether a device is chosen, to say why a preview can't start yet.
    let hasDevice: Bool

    var body: some View {
        HStack(spacing: 0) {
            if self.recordingViewModel.isPreviewing {
                self.pauseButton

                Divider()
                    .frame(height: 16)

                self.stopButton
            } else {
                self.previewButton
            }
        }
        .takeButtonCapsule()
        .animation(.smooth, value: self.recordingViewModel.isPreviewing)
        .animation(.smooth, value: self.recordingViewModel.isPaused)
    }

    private var previewButton: some View {
        Button {
            Task {
                await self.recordingViewModel.startPreview()
            }
        } label: {
            TakeButtonLabel(title: .previewTake, systemImage: "eye")
        }
        .disabled(!self.recordingViewModel.canPreview)
        .help(self.explanation)
    }

    private var pauseButton: some View {
        Button {
            self.recordingViewModel.togglePause()
        } label: {
            TakeButtonLabel(title: self.recordingViewModel.isPaused ? .previewResume : .previewPause,
                            systemImage: self.recordingViewModel.isPaused ? "play.fill" : "pause.fill")
        }
        .disabled(!self.recordingViewModel.canPause)
        .help(.previewPauseHelp)
    }

    private var stopButton: some View {
        Button {
            self.recordingViewModel.stopTake()
        } label: {
            TakeButtonLabel(title: .previewStop, systemImage: "stop.fill", isStop: true)
        }
        .disabled(!self.recordingViewModel.canStop)
        .help(.previewStopHelp)
    }

    private var explanation: LocalizedStringResource {
        if self.recordingViewModel.isManual {
            return .previewTakeByHand
        }

        return self.hasDevice ? .previewTakeHelp : .previewTakeNoDevice
    }
}

/// An icon and a title, which change into others smoothly. Red is kept for what stops.
private struct TakeButtonLabel: View {
    let title: LocalizedStringResource
    let systemImage: String
    var isStop = false

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Label {
            Text(self.title)
                .contentTransition(.opacity)
        } icon: {
            Image(systemName: self.systemImage)
                .foregroundStyle(self.iconStyle)
                .contentTransition(.symbolEffect(.replace))
        }
        .labelStyle(.titleAndIcon)
    }

    private var iconStyle: AnyShapeStyle {
        guard self.isEnabled else {
            return AnyShapeStyle(.tertiary)
        }

        return self.isStop ? AnyShapeStyle(.red) : AnyShapeStyle(.primary)
    }
}

/// A button in a capsule of glass, which it may share with others.
private struct TakeButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(self.isEnabled ? .primary : .tertiary)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .contentShape(.rect)
    }
}

private extension View {

    /// One capsule of glass around the buttons, as tall as the toolbar's others.
    func takeButtonCapsule() -> some View {
        return self
            .buttonStyle(TakeButtonStyle())
            .fixedSize()
            .glassEffect(.regular.interactive(), in: .capsule)
    }
}
