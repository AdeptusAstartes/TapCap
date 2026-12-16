//
//  PlaybackViewModel.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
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
    private(set) var folder: String?
    private(set) var video: TakeVideo = .combined

    /// Shows one of a take's videos, or nothing.
    func load(folder: String?, video: TakeVideo) {
        self.player?.pause()
        self.player = nil
        self.folder = folder
        self.video = video

        guard let folder else {
            self.viewState = .empty
            return
        }

        do {
            let take = try Take.load(folder: URL(fileURLWithPath: folder))
            let url = take.url(of: video)

            guard FileManager.default.fileExists(atPath: url.path) else {
                if video == .recording {
                    self.viewState = .failed(message: "This take's recording (\(video.fileName)) is missing.")
                } else {
                    self.viewState = .notExported
                }

                return
            }

            self.player = AVPlayer(url: url)
            self.viewState = .ready
        } catch {
            self.viewState = .failed(message: String(describing: error))
        }
    }

    /// Loads the video again, after a render has replaced it.
    func reload() {
        self.load(folder: self.folder, video: self.video)
    }
}
