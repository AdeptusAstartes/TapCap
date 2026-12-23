//
//  TakePreviewViewModel.swift
//  TapCap
//
//  Created on 12/20/26.
//

import TapCapCore
import AVFoundation
import CoreVideo
import QuartzCore

/// Backs the center's Preview: the selected take's recording, playing, with its own touches drawn live in the
/// style being edited, so a change shows at once on the take's real touches, with nothing rendered. It plays
/// only while it's showing.
@MainActor
@Observable
final class TakePreviewViewModel: FrameSource {

    enum ViewState: Equatable {
        case noTake
        case loading
        case ready
        case failed(message: String)
    }

    private(set) var viewState: ViewState = .noTake
    private(set) var isPlaying = false

    /// Where playback is and how long the recording is, in seconds, for the scrubber.
    private(set) var currentTime = 0.0
    private(set) var duration = 0.0

    /// The recording's size in pixels, so it can be shown at its own shape.
    private(set) var videoSize = CGSize(width: 1, height: 1)

    // Whether it's on screen: a take loaded while it is starts playing.
    @ObservationIgnored private var isShown = false

    private let editor: StyleEditorViewModel
    @ObservationIgnored private var folder: URL?
    @ObservationIgnored private var touches: [Touch] = []
    @ObservationIgnored private var player: AVPlayer?
    @ObservationIgnored private var output: AVPlayerItemVideoOutput?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?

    // The last frame the player gave, shown again until it gives a new one (while paused, for example).
    @ObservationIgnored private var frame: CVPixelBuffer?

    // Where playback was when the display last asked for a frame: the touches are drawn for exactly that moment.
    // Not when `frame` was recorded: the simulator records a frame only when its screen changes, and touches
    // move while it's still.
    @ObservationIgnored private var touchTime = 0.0

    init(editor: StyleEditorViewModel) {
        self.editor = editor
    }

    /// Loads the selected take, or nothing. The same take again keeps playing where it is.
    func load(folder: URL?) {
        if folder == self.folder {
            return
        }

        self.unload()
        self.folder = folder

        guard let folder else {
            return
        }

        self.viewState = .loading

        Task {
            do {
                let take = try Take.load(folder: folder)
                let touches = try await TakeExporter.touches(of: take)
                let info = try await VideoInfo.load(url: take.recordingURL)

                // Another take was selected while this one loaded.
                guard self.folder == folder else {
                    return
                }

                self.touches = touches
                self.videoSize = CGSize(width: info.width, height: info.height)
                self.duration = info.duration
                self.makePlayer(url: take.recordingURL)
                self.viewState = .ready
            } catch {
                if self.folder == folder {
                    self.viewState = .failed(message: String(describing: error))
                }
            }
        }
    }

    func playOrPause() {
        guard let player = self.player else {
            return
        }

        if self.isPlaying {
            player.pause()
        } else {
            player.play()
        }

        self.isPlaying.toggle()
    }

    func pause() {
        self.player?.pause()
        self.isPlaying = false
    }

    /// It came on screen: it plays, from where it was.
    func show() {
        self.isShown = true
        self.player?.play()
        self.isPlaying = self.player != nil
    }

    /// It went off screen: it pauses.
    func hide() {
        self.isShown = false
        self.pause()
    }

    /// Moves playback to a moment, exactly, so the touches drawn match the frame.
    func seek(to seconds: Double) {
        self.currentTime = seconds
        self.player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    // MARK: - FrameSource
    func currentFrame() -> CVPixelBuffer? {
        guard let output = self.output else {
            return nil
        }

        // The frame for the moment the display shows next, when the player has a new one.
        let time = output.itemTime(forHostTime: CACurrentMediaTime())

        if output.hasNewPixelBuffer(forItemTime: time), let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) {
            self.frame = buffer
        }

        if time.isNumeric {
            self.touchTime = time.seconds
        }

        return self.frame
    }

    /// The take's touches at the moment showing, in the style as it is right now.
    func currentTouches() -> TouchFrame {
        return TouchOverlay(touches: self.touches, style: self.editor.style).frame(at: self.touchTime)
    }

    // MARK: - Playing
    private func makePlayer(url: URL) {
        let item = AVPlayerItem(url: url)
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true
        ])
        item.add(output)

        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.actionAtItemEnd = .none

        // The scrubber follows playback.
        self.timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 20), queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                self?.currentTime = time.seconds
            }
        }

        // It loops: back to the start at the end, still playing.
        self.endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item,
                                                                  queue: .main) { [weak player] _ in
            player?.seek(to: .zero)
        }

        self.player = player
        self.output = output

        if self.isShown {
            self.player?.play()
            self.isPlaying = true
        }
    }

    private func unload() {
        self.player?.pause()

        if let timeObserver = self.timeObserver {
            self.player?.removeTimeObserver(timeObserver)
        }

        if let endObserver = self.endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }

        self.timeObserver = nil
        self.endObserver = nil
        self.player = nil
        self.output = nil
        self.frame = nil
        self.touchTime = 0
        self.touches = []
        self.isPlaying = false
        self.currentTime = 0
        self.duration = 0
        self.viewState = .noTake
    }
}
