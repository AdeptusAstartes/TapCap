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

    /// The box's size in video pixels: room for the largest touch size (200 px) and the
    /// pulses, rings and flames that reach beyond it. Drawn scaled down to fit the panel.
    static let canvasSize = 500

    /// The pause between one gesture finishing and the next starting, in seconds: long enough for each
    /// to be seen on its own, rather than as one restless loop.
    static let pause = 1.5

    private let editor: StyleEditorViewModel
    @ObservationIgnored private var background: CVPixelBuffer?

    // A stand-in app screen, shown while a distortion effect is on (a plain background
    // has nothing to bend).
    @ObservationIgnored private var pattern: CVPixelBuffer?

    // When the gesture showing now started.
    @ObservationIgnored private var cycleStart = CACurrentMediaTime()

    init(editor: StyleEditorViewModel) {
        self.editor = editor
        self.makeBackground()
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
        let period = overlay.composer.endTime(of: touch) + Self.pause
        let now = CACurrentMediaTime()

        if now - self.cycleStart > period {
            self.cycleStart = now
        }

        return overlay.frame(at: now - self.cycleStart)
    }

    // The gesture as a touch starting at time 0, in the middle of the box.
    private var touch: Touch? {
        let size = Double(Self.canvasSize)
        let center = VideoPoint(x: size / 2, y: size / 2)

        switch self.gesture {
        case .off:
            return nil

        case .tap:
            return Touch(kind: .tap, start: 0, from: center, to: center, move: 0)

        case .longPress:
            return Touch(kind: .longPress, start: 0, from: center, to: center, move: 1)

        case .swipe:

            // Straight up the middle at about the pace of a Maestro scroll.
            return Touch(kind: .swipe, start: 0, from: VideoPoint(x: size / 2, y: size * 0.78),
                         to: VideoPoint(x: size / 2, y: size * 0.22), move: 0.35)
        }
    }

    private func makeBackground() {
        self.background = try? FrameMaker.makeSolidFrame(width: Self.canvasSize, height: Self.canvasSize, gray: self.backdrop.gray)
        self.pattern = try? FrameMaker.makePatternFrame(width: Self.canvasSize, height: Self.canvasSize, gray: self.backdrop.gray)
    }
}
