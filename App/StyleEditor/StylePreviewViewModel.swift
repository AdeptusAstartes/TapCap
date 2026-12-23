//
//  StylePreviewViewModel.swift
//  TapCap
//
//  Created on 12/16/26.
//

import TapCapCore
import CoreGraphics
import CoreVideo
import QuartzCore

/// Backs the style panel's preview box: one gesture, repeating, in the style being edited, on a
/// black or white background. Every frame is drawn with the current style, so slider changes
/// show at once.
@MainActor
@Observable
final class StylePreviewViewModel: FrameSource {

    enum Gesture: String, CaseIterable {
        case off
        case tap
        case longPress
        case swipe

        var title: LocalizedStringResource {
            switch self {
            case .off:
                return .touchPreviewOff

            case .tap:
                return .touchPreviewTap

            case .longPress:
                return .touchPreviewLongPress

            case .swipe:
                return .touchPreviewSwipe
            }
        }
    }

    enum Backdrop: String, CaseIterable {
        case black
        case white

        var title: LocalizedStringResource {
            switch self {
            case .black:
                return .touchPreviewBlackBackground

            case .white:
                return .touchPreviewWhiteBackground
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

    /// The gesture repeating in the box, or off.
    var gesture: Gesture = .tap {
        didSet {
            self.pausedAt = nil
            self.cycleStart = CACurrentMediaTime()
        }
    }

    private(set) var backdrop: Backdrop = .black {
        didSet {
            self.makeBackground()
        }
    }

    /// Whether the gesture is frozen where it was. Changes to the style still show.
    var isPaused: Bool {
        return self.pausedAt != nil
    }

    /// The box's size in video pixels, drawn scaled down to fit the panel.
    static let canvasSize = PreviewGesture.canvasSize

    private let editor: StyleEditorViewModel
    @ObservationIgnored private var background: CVPixelBuffer?

    // A stand-in app screen, shown while a distortion effect is on (a plain background
    // has nothing to bend).
    @ObservationIgnored private var pattern: CVPixelBuffer?

    // When the gesture showing now started.
    @ObservationIgnored private var cycleStart = CACurrentMediaTime()

    // When it was paused, or nil while it plays.
    private var pausedAt: CFTimeInterval?

    init(editor: StyleEditorViewModel) {
        self.editor = editor
        self.makeBackground()
    }

    func select(backdrop: Backdrop) {
        self.backdrop = backdrop
    }

    /// Freezes the gesture, or carries on from where it was frozen.
    func togglePause() {
        let now = CACurrentMediaTime()

        if let pausedAt = self.pausedAt {
            self.cycleStart += now - pausedAt
            self.pausedAt = nil
        } else {
            self.pausedAt = now
        }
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

        if let pausedAt = self.pausedAt {
            return overlay.frame(at: pausedAt - self.cycleStart)
        }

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
