//
//  RenderProgressView.swift
//  TapCap
//
//  Created on 12/17/26.
//

import SwiftUI

/// The player's pane while its take renders.
struct RenderProgressView: View {
    let viewModel: RecordingViewModel

    var body: some View {
        VStack(spacing: 12) {
            Text(self.viewModel.statusText)
                .foregroundStyle(.secondary)

            ProgressView(value: self.viewModel.progress)
                .tint(.raspberry)
                .frame(maxWidth: 240)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
