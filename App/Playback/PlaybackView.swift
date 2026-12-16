//
//  PlaybackView.swift
//  Adept
//
//  Created on 12/15/26.
//

import AVKit
import SwiftUI

/// A take's rendered preview.mp4 in SwiftUI's VideoPlayer, with a note when it was rendered in
/// a different style than the current one.
///
/// VideoPlayer is built on AppKit's AVPlayerView, so the target links AVKit explicitly
/// (OTHER_LDFLAGS): with only `import AVKit`, the linker drops AVKit because no symbol of it is
/// used directly, AVPlayerView isn't there at run time, and VideoPlayer crashes on first use
/// ("failed to demangle superclass of VideoPlayerView").
struct PlaybackView: View {
    let viewModel: PlaybackViewModel
    let takesViewModel: TakesViewModel

    var body: some View {
        VStack(spacing: 0) {
            if self.takesViewModel.isSelectedTakeOutOfDate {
                HStack {
                    Label("This video was rendered in a different style.", systemImage: "exclamationmark.triangle")
                        .font(.callout)

                    Spacer()

                    Button("Re-render") {
                        self.takesViewModel.export()
                    }
                    .disabled(!self.takesViewModel.canExport)
                }
                .padding(10)
                .background(.yellow.opacity(0.18))
            }

            switch self.viewModel.viewState {
            case .empty:
                Color.black

            case .notExported:
                VStack(spacing: 12) {
                    Text("This take hasn't been rendered yet.")
                        .foregroundStyle(.secondary)

                    Button("Render") {
                        self.takesViewModel.export()
                    }
                    .disabled(!self.takesViewModel.canExport)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            case .ready:
                if let player = self.viewModel.player {
                    VideoPlayer(player: player)
                }

            case .failed(let message):
                Text(message)
                    .foregroundStyle(.secondary)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
