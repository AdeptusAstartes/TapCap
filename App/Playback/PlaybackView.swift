//
//  PlaybackView.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import AVKit
import SwiftUI

/// One of a take's videos in SwiftUI's VideoPlayer, with a note when a rendered video was
/// rendered in a different style than the current one. The touch overlay plays over a
/// checkerboard, so its transparency shows.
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
            if self.takesViewModel.isPlayingOutOfDate && self.viewModel.video != .recording {
                HStack {
                    Label("This video was rendered in a different style.", systemImage: "exclamationmark.triangle")
                        .font(.callout)

                    Spacer()

                    Button("Use This Video's Style") {
                        self.takesViewModel.usePlayingStyle()
                    }
                    .help("Make the style this video was rendered in the current style.")

                    Button("Re-render") {
                        self.takesViewModel.render()
                    }
                    .disabled(!self.takesViewModel.canRender)
                    .help("Render this take again in the current style.")
                }
                .padding(10)
                .background(.yellow.opacity(0.18))
            }

            switch self.viewModel.viewState {
            case .empty:
                Color.black

            case .notExported:
                VStack(spacing: 12) {
                    Text("This take's \(self.viewModel.video.title.lowercased()) hasn't been rendered yet.")
                        .foregroundStyle(.secondary)

                    Button("Render") {
                        self.takesViewModel.render()
                    }
                    .disabled(!self.takesViewModel.canRender)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            case .ready:
                if let player = self.viewModel.player {
                    if self.viewModel.video == .touchOverlay {
                        VideoPlayer(player: player)
                            .background(Checkerboard())
                    } else {
                        VideoPlayer(player: player)
                    }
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
