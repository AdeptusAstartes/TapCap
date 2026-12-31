//
//  StatusLine.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// The bar under the panes. Clicking it opens or closes the output drawer. During a take
/// or a render it shows what's happening, the take's time so far, the touch count, and the output's newest line; after a failed
/// take, that it failed, and after one with warnings, how many.
struct StatusLine: View {
    let viewModel: RecordingViewModel
    let layoutViewModel: CenterLayoutViewModel

    var body: some View {
        HStack(spacing: 10) {
            // Beside the button that shows the output, not in it: a button can't have another inside.
            if self.viewModel.isRendering {
                RenderStatus(viewModel: self.viewModel)
            }

            self.outputButton
        }
        .padding(.horizontal, 12)
        .background(.bar)
    }

    private var outputButton: some View {
        Button {
            self.layoutViewModel.toggleOutput()
        } label: {
            HStack(spacing: 10) {
                if !self.viewModel.isRendering {
                    self.status
                }

                if self.viewModel.isBusy, let line = self.viewModel.output.last {
                    Text(line)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Spacer(minLength: 8)

                Image(systemName: self.layoutViewModel.isOutputShown ? "chevron.down" : "chevron.up")
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(self.layoutViewModel.isOutputShown ? .outputHide : .outputShow)
    }

    @ViewBuilder
    private var status: some View {
        if self.viewModel.isBusy {
            ProgressView()
                .controlSize(.small)

            Text(self.viewModel.statusText)
                .fontWeight(.medium)

            if let clock = self.viewModel.clock {
                TakeClockView(clock: clock)
            }

            if self.viewModel.countsLiveTouches {
                Text(.takeTouches(count: self.viewModel.liveTouches))
                    .foregroundStyle(.secondary)
            }
        } else if self.viewModel.lastTakeFailed {
            Label(.recordStatusFailed, systemImage: "xmark.octagon.fill")
                .foregroundStyle(.red)
        } else if !self.viewModel.warnings.isEmpty {
            // Only how many: the drawer a click opens has them in full.
            // Yellow like Xcode's, with the words in the usual color: yellow ones can't be read in light mode.
            Label {
                Text(.recordStatusWarnings(count: self.viewModel.warnings.count))
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
            }
        } else {
            Label(.outputTitle, systemImage: "terminal")
                .foregroundStyle(.secondary)
        }
    }
}

/// While videos render: how far along they are, and a button to stop.
private struct RenderStatus: View {
    let viewModel: RecordingViewModel

    var body: some View {
        ProgressView()
            .controlSize(.small)

        Text(self.viewModel.statusText)
            .fontWeight(.medium)

        if let clock = self.viewModel.clock {
            TakeClockView(clock: clock)
        }

        ProgressView(value: self.viewModel.progress)
            .tint(.raspberry)
            .frame(width: 120)

        Button(.recordStop) {
            self.viewModel.stopRender()
        }
        .controlSize(.small)
        .disabled(!self.viewModel.canStopRender)
        .help(.recordStopRenderHelp)
    }
}
