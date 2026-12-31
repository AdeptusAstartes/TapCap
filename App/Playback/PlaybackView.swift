//
//  PlaybackView.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import AVKit
import SwiftUI

/// One of a take's videos in SwiftUI's VideoPlayer, with a note when a rendered video was
/// rendered in a different style than the current one, or before Click Track was changed. The touch overlay plays over a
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
            let hasOtherStyle = self.takesViewModel.isPlayingOutOfDate && self.viewModel.video != .recording

            if hasOtherStyle || self.takesViewModel.isClickTrackOutOfDate {
                HStack {
                    Label(hasOtherStyle ? .playbackOutOfDate : .playbackClickTrackOutOfDate, systemImage: "exclamationmark.triangle")
                        .font(.callout)

                    Spacer()

                    if hasOtherStyle {
                        Button(.styleReset) {
                            self.takesViewModel.usePlayingStyle()
                        }
                        .disabled(!self.takesViewModel.canUsePlayingStyle)
                        .help(.playbackResetStyleHelp)
                    }

                    Button(.takeRerender) {
                        self.takesViewModel.render()
                    }
                    .disabled(!self.takesViewModel.canRender)
                    .help(.playbackRerenderHelp)
                }
                .padding(10)
                .background(.yellow.opacity(0.18))
            }

            switch self.viewModel.viewState {
            case .empty:
                StageBackground()

            case .notExported:
                VStack(spacing: 12) {
                    Text(self.viewModel.video == .touchOverlay ? .playbackNotRenderedOverlay : .playbackNotRenderedCombined)
                        .foregroundStyle(.secondary)

                    Button(.takeRender) {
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
