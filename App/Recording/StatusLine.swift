//
//  StatusLine.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// The bar under the panes. Clicking it opens or closes the output drawer. During a take
/// or a render it shows what's happening, the touch count, and the output's newest line; after a failed
/// take, that it failed, and after one with warnings, what they are.
struct StatusLine: View {
    let viewModel: RecordingViewModel
    let layoutViewModel: CenterLayoutViewModel

    var body: some View {
        Button {
            self.layoutViewModel.toggleOutput()
        } label: {
            HStack(spacing: 10) {
                if self.viewModel.isBusy {
                    ProgressView()
                        .controlSize(.small)

                    Text(self.viewModel.statusText)
                        .fontWeight(.medium)

                    if case .taking = self.viewModel.viewState, self.viewModel.countsLiveTouches {
                        Text(.takeTouches(count: self.viewModel.liveTouches))
                            .foregroundStyle(.secondary)
                    }

                    if self.viewModel.isRendering {
                        ProgressView(value: self.viewModel.progress)
                            .tint(.raspberry)
                            .frame(width: 120)
                    }
                } else if self.viewModel.lastTakeFailed {
                    Label(.recordStatusFailed, systemImage: "xmark.octagon.fill")
                        .foregroundStyle(.red)
                } else if let warning = self.viewModel.warningSummary {
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else {
                    Label(.outputTitle, systemImage: "terminal")
                        .foregroundStyle(.secondary)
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
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(.bar)
        .help(self.layoutViewModel.isOutputShown ? .outputHide : .outputShow)
    }
}
