//
//  PlaybackViewModel.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import AVFoundation
import Foundation

/// Plays a take's exported `preview.mp4`: the recording with the touches baked in, exactly as
/// exported. Style changes are seen instantly on the Live Simulator; a take shows them once
/// it's exported again.
@MainActor
@Observable
final class PlaybackViewModel {

    enum ViewState: Equatable {
        case empty

        // The take has no preview.mp4 yet.
        case notExported

        case ready
        case failed(message: String)
    }

    private(set) var viewState: ViewState = .empty
    private(set) var player: AVPlayer?

    /// The take showing.
    private(set) var folder: String?

    /// Shows a take, or nothing.
    func load(folder: String?) {
        self.player?.pause()
        self.player = nil
        self.folder = folder

        guard let folder else {
            self.viewState = .empty
            return
        }

        do {
            let take = try Take.load(folder: URL(fileURLWithPath: folder))

            guard take.isExported else {
                self.viewState = .notExported
                return
            }

            self.player = AVPlayer(url: take.previewURL)
            self.viewState = .ready
        } catch {
            self.viewState = .failed(message: String(describing: error))
        }
    }

    /// Loads the take again, after an export has replaced its preview.mp4.
    func reload() {
        self.load(folder: self.folder)
    }
}
