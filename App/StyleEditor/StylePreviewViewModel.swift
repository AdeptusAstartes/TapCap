//
//  StylePreviewViewModel.swift
//  TapCap
//
//  Created on 12/16/26.
//

import TapCapCore
import Foundation
import CoreGraphics
import CoreVideo
import QuartzCore

/// Backs the style panel's preview box. Sample: one gesture, repeating, in the style being edited, on a
/// black or white background. Take: the selected take playing with its own touches (`TakePreviewViewModel`).
/// Every frame is drawn with the current style, so slider changes show at once.
@MainActor
@Observable
final class StylePreviewViewModel: FrameSource {

    enum Gesture: String, CaseIterable {
        case off
        case tap
        case longPress
        case swipe

        var title: String {
            switch self {
            case .off:
                return "Off"

            case .tap:
                return "Tap"

            case .longPress:
                return "Long press"

            case .swipe:
                return "Swipe"
            }
        }
    }

    /// What the box shows.
    enum Source: String, CaseIterable {
        case sample
        case take

        var title: String {
            switch self {
            case .sample:
                return "Sample"

            case .take:
                return "Take"
            }
        }
    }

    enum Backdrop: String, CaseIterable {
        case black
        case white

        var title: String {
            switch self {
            case .black:
                return "Black"

            case .white:
                return "White"
            }
        }

        var gray: CGFloat {
            switch self {
            case .black:
                return 0

            case .white:
                return 1
            }
        }
    }

    /// Whether the box shows the sample gesture or the selected take. Take needs a take, and the take shows
    /// in only one place: popped out into its own window, the box goes back to Sample.
    private(set) var source: Source = .sample

    /// The gesture repeating in the box, or off.
    var gesture: Gesture = .tap {
        didSet {
            self.cycleStart = CACurrentMediaTime()
        }
    }

    private(set) var backdrop: Backdrop = .black {
        didSet {
            self.makeBackground()
        }
    }

    /// The box's size in video pixels, drawn scaled down to fit the panel.
    static let canvasSize = PreviewGesture.canvasSize

    let takePreview: TakePreviewViewModel
    private let editor: StyleEditorViewModel
    @ObservationIgnored private var background: CVPixelBuffer?

    // A stand-in app screen, shown while a distortion effect is on (a plain background
    // has nothing to bend).
    @ObservationIgnored private var pattern: CVPixelBuffer?

    // When the gesture showing now started.
    @ObservationIgnored private var cycleStart = CACurrentMediaTime()

    init(editor: StyleEditorViewModel) {
        self.editor = editor
        self.takePreview = TakePreviewViewModel(editor: editor)
        self.makeBackground()
    }

    /// Whether Take can be picked: only with a take selected.
    var canShowTake: Bool {
        return self.takePreview.viewState != .noTake
    }

    func select(source: Source) {
        if source == .take && !self.canShowTake {
            return
        }

        self.source = source
    }

    /// Pops the take out into its own window; the box goes back to the sample.
    func popOutTake() {
        self.takePreview.popOut()
        self.source = .sample
    }

    /// The selected take changed: with none, the box goes back to the sample.
    func selectTake(folder: URL?) {
        self.takePreview.load(folder: folder)

        if folder == nil {
            self.source = .sample
        }
    }

    func select(backdrop: Backdrop) {
        self.backdrop = backdrop
    }

    func currentFrame() -> CVPixelBuffer? {
        if self.editor.style.hasDistortion {
            return self.pattern
        }

        return self.background
    }

    /// The gesture at this moment. It starts again once it's finished and the pause is over;
    /// how long that is follows the style, so long effects play out in full.
    func currentTouches() -> TouchFrame {
        guard let touch = self.touch else {
            return TouchFrame()
        }

        let overlay = TouchOverlay(touches: [touch], style: self.editor.style)
        let period = overlay.composer.endTime(of: touch) + PreviewGesture.pause
        let now = CACurrentMediaTime()

        if now - self.cycleStart > period {
            self.cycleStart = now
        }

        return overlay.frame(at: now - self.cycleStart)
    }

    // The gesture as a touch starting at time 0, in the middle of the box: the same gestures as the showcase
    // clips (`PreviewGesture`).
    private var touch: Touch? {
        return PreviewGesture(rawValue: self.gesture.rawValue)?.touch()
    }

    private func makeBackground() {
        self.background = try? FrameMaker.makeSolidFrame(width: Self.canvasSize, height: Self.canvasSize, gray: self.backdrop.gray)
        self.pattern = try? FrameMaker.makePatternFrame(width: Self.canvasSize, height: Self.canvasSize, gray: self.backdrop.gray)
    }
}
