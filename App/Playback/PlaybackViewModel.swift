//
//  PlaybackViewModel.swift
//  TapCap
//
//  Created on 12/15/26.
//

import TapCapCore
import AVFoundation
import Foundation

/// Plays one of a take's videos: the recording, the touch overlay, or the combined video (the
/// recording with the touches drawn in, exactly as rendered). Style changes are seen instantly
/// on the Live Simulator; a take shows them once it's rendered again.
@MainActor
@Observable
final class PlaybackViewModel {

    enum ViewState: Equatable {
        case empty

        // The video showing is rendered, and the take hasn't been yet.
        case notExported

        case ready
        case failed(message: String)
    }

    private(set) var viewState: ViewState = .empty
    private(set) var player: AVPlayer?

    /// The take showing, and which of its videos.
    private(set) var folder: URL?
    private(set) var video: TakeVideo = .combined

    /// The size it's at, or nil for the size it was recorded.
    private var output: VideoOutput?

    /// Shows one of a take's videos, or nothing.
    func load(folder: URL?, video: TakeVideo, output: VideoOutput? = nil) {
        self.player?.pause()
        self.player = nil
        self.folder = folder
        self.video = video
        self.output = output

        guard let folder else {
            self.viewState = .empty
            return
        }

        do {
            let take = try Take.load(folder: folder)

            guard take.has(video: video, output: output) else {
                if video == .recording {
                    self.viewState = .failed(message: String(localized: .playbackRecordingMissing(file: video.fileName)))
                } else {
                    self.viewState = .notExported
                }

                return
            }

            self.player = AVPlayer(url: take.url(of: video, output: output))
            self.viewState = .ready
        } catch {
            self.viewState = .failed(message: String(describing: error))
        }
    }

    func playOrPause() {
        guard let player = self.player else {
            return
        }

        if player.rate == 0 {
            player.playFromStartIfEnded()
        } else {
            player.pause()
        }
    }

    /// Loads the video again, after a render has replaced it.
    func reload() {
        self.load(folder: self.folder, video: self.video, output: self.output)
    }
}
