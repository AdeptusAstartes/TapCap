//
//  LiveSimulatorViewModel.swift
//  Adept
//
//  Created on 12/15/26.
//

import AdeptCore
import CoreGraphics
import CoreVideo
import Foundation
import QuartzCore

/// Backs the Live Simulator: the simulator's screen, live (or a screenshot if it can't be shown
/// live), with touches drawn over it in the style being edited. This is where style changes are
/// seen instantly: the user makes touches with the mouse (click to tap, drag to swipe, hold for
/// a long press), or plays a loop of sample touches. During a take it shows Maestro's touches.
@MainActor
@Observable
final class LiveSimulatorViewModel: FrameSource {

    enum ViewState: Equatable {
        case loading

        // Showing the simulator's screen: live, or a screenshot if it can't be shown live.
        case ready(deviceName: String, live: Bool)

        // No simulator booted (or the screenshot failed): showing a blank phone-sized screen.
        case noSimulator(message: String)

        // Metal couldn't be set up, so nothing can be drawn.
        case noGPU(message: String)
    }

    private(set) var viewState: ViewState = .loading

    /// The frame the touches are drawn over: the live screen's frame, or a still.
    private(set) var background: CVPixelBuffer?

    /// Why the simulator isn't live, if it isn't.
    private(set) var liveError: String?

    /// Plays the sample touches on a loop, as well as the ones made with the mouse.
    var isPlayingSample = false

    let loopLength = 4.0

    // A press shorter than this, that doesn't move, is a tap; longer is a long press.
    private let longPressThreshold = 0.35

    // A press that moves this far (in view points) is a swipe.
    private let swipeThreshold = 8.0

    private let editor: StyleEditorViewModel
    private let simulatorManager = SimulatorManager()
    private let startTime = CACurrentMediaTime()

    // The simulator showing, live.
    @ObservationIgnored private var screen: SimulatorScreen?
    private var udid: String?

    /// Following a take: the view runs `ScreenHistory.delay` behind the simulator, and Maestro's
    /// touches are drawn at the moments they happened.
    private(set) var isFollowingTake = false

    @ObservationIgnored private var history: ScreenHistory?
    @ObservationIgnored private var recordingStart: Date?
    @ObservationIgnored private var takeTouches: [Touch] = []
    @ObservationIgnored private var takeColors: [RGBColor?] = []

    // Sample touches, placed for the background's size, with their sampled colors.
    private var sampleTouches: [Touch] = []
    private var sampleColors: [RGBColor?] = []

    // Touches made with the mouse, in preview time, and the one being made right now.
    private var madeTouches: [Touch] = []
    private var madeColors: [RGBColor?] = []
    private var pressing: Touch?
    private var pressingColor: RGBColor?
    private var pressStartPoint = CGPoint.zero

    init(editor: StyleEditorViewModel) {
        self.editor = editor

        if let error = RenderManager.shared.setupError {
            self.viewState = .noGPU(message: error)
        }
    }

    /// Whether the simulator is showing live (so there's nothing to refresh).
    var isLive: Bool {
        if case .ready(_, let live) = self.viewState {
            return live
        }

        return false
    }

    var statusText: String {
        switch self.viewState {
        case .loading:
            return "Getting the simulator's screen…"

        case .ready(let deviceName, let live):
            let source = live ? "\(deviceName), live" : "\(deviceName) (a still: \(self.liveError ?? "it can't be shown live"))"
            return "\(source). Click to tap, drag to swipe, hold for a long press."

        case .noSimulator(let message):
            return message

        case .noGPU(let message):
            return message
        }
    }

    /// Shows a simulator: live if possible, otherwise a screenshot. Nil shows a blank screen.
    func show(udid: String?) async {
        if case .noGPU = self.viewState {
            return
        }

        self.screen?.stop()
        self.screen = nil
        self.udid = udid
        self.liveError = nil
        self.viewState = .loading

        guard let udid else {
            try? self.showBlankBackground(message: "No simulator is booted, so this is a blank screen. Click to tap, drag to swipe, hold for a long press.")
            return
        }

        let name = (try? await self.simulatorManager.bootedDevices())?.first { device in
            return device.udid == udid
        }?.name ?? "Simulator"

        do {
            let screen = try await self.simulatorManager.liveScreen(udid: udid)

            guard let frame = screen.currentFrame() else {
                throw SimulatorScreenError.noScreen(name)
            }

            self.screen = screen
            self.setBackground(frame: frame)
            self.viewState = .ready(deviceName: name, live: true)
            return
        } catch {
            self.liveError = String(describing: error)
        }

        // The fallback: a still screenshot.
        do {
            self.setBackground(frame: try await self.simulatorManager.screenshot(udid: udid))
            self.viewState = .ready(deviceName: name, live: false)
        } catch {
            try? self.showBlankBackground(message: "Couldn't get the simulator's screen: \(error)")
        }
    }

    /// Shows the same simulator again (a fresh screenshot, or a new live connection).
    func refreshBackground() async {
        await self.show(udid: self.udid)
    }

    // MARK: - Following a take
    /// A take is starting: from now on the view runs behind the simulator.
    func beginTake() {
        self.isFollowingTake = true
        self.recordingStart = nil
        self.takeTouches = []
        self.takeColors = []

        if let renderer = RenderManager.shared.renderer {
            self.history = ScreenHistory(renderer: renderer)
        }
    }

    /// The moment recording began, which the touches' times count from.
    func recordingStarted(at time: Date) {
        self.recordingStart = time
    }

    /// A touch Maestro made, read from its log. It's drawn at the moment it happened.
    func showTakeTouch(touch: Touch) {
        self.takeTouches.append(touch)
        self.takeColors.append(self.takeColor(touch: touch))
    }

    /// The take is over: back to the simulator as it is now.
    func endTake() {
        self.isFollowingTake = false
        self.history = nil
        self.recordingStart = nil
        self.takeTouches = []
        self.takeColors = []
    }

    func canvasSize() -> CGSize? {
        guard self.isFollowingTake, let screen = self.screen else {
            return nil
        }

        return screen.size
    }

    /// With color sampling on, the color under the touch in the frame just before it (from the
    /// half-size history, so the point is halved).
    private func takeColor(touch: Touch) -> RGBColor? {
        guard self.editor.sampling.enabled, let start = self.recordingStart,
              let frame = self.history?.frame(at: start.addingTimeInterval(touch.start - 1.0 / 30)) else {
            return nil
        }

        var settings = self.editor.sampling
        settings.radius /= 2
        return ColorSampler.color(in: frame, at: VideoPoint(x: touch.from.x / 2, y: touch.from.y / 2), settings: settings)
    }

    func currentFrame() -> CVPixelBuffer? {
        if self.isFollowingTake, let screen = self.screen, let live = screen.currentFrame(), let history = self.history {
            let now = Date()
            history.record(frame: live, at: now)
            return history.frame(at: now.addingTimeInterval(-ScreenHistory.delay)) ?? live
        }

        if let screen = self.screen, let frame = screen.currentFrame() {

            // The simulator can swap to a new surface (a rotation, say).
            if frame !== self.background {
                self.setBackground(frame: frame)
            }

            return frame
        }

        return self.background
    }

    /// The shapes to draw right now.
    func currentShapes() -> [ShapeDraw] {
        if self.isFollowingTake {
            guard let start = self.recordingStart else {
                return []
            }

            let shownTime = Date().addingTimeInterval(-ScreenHistory.delay).timeIntervalSince(start)
            let colors = self.colorsIfSampling(colors: self.takeColors)
            return TouchOverlay(touches: self.takeTouches, style: self.editor.style, colors: colors).shapes(at: shownTime)
        }

        let now = self.previewTime()
        let style = self.editor.style
        var shapes: [ShapeDraw] = []

        if self.isPlayingSample {
            let loopTime = now.truncatingRemainder(dividingBy: self.loopLength)
            let sample = TouchOverlay(touches: self.sampleTouches, style: style, colors: self.colorsIfSampling(colors: self.sampleColors))
            shapes.append(contentsOf: sample.shapes(at: loopTime))
        }

        var touches = self.madeTouches
        var colors = self.madeColors

        if let pressing = self.pressing {
            touches.append(self.liveTouch(pressing: pressing, now: now))
            colors.append(self.pressingColor)
        }

        let made = TouchOverlay(touches: touches, style: style, colors: self.colorsIfSampling(colors: colors))
        shapes.append(contentsOf: made.shapes(at: now))
        self.forgetFinishedTouches(now: now)
        return shapes
    }

    // MARK: - Mouse touches
    /// The mouse went down or moved. The first call starts the touch at the starting point.
    func pressChanged(start: CGPoint, current: CGPoint, viewSize: CGSize) {
        if self.pressing == nil {
            self.pressBegan(at: start, viewSize: viewSize)
        }

        self.pressMoved(to: current, viewSize: viewSize)
    }

    /// The mouse went down at a point in the preview view.
    private func pressBegan(at point: CGPoint, viewSize: CGSize) {
        guard let pixel = self.videoPoint(from: point, viewSize: viewSize) else {
            return
        }

        self.pressStartPoint = point
        var touch = Touch(kind: .longPress, start: self.previewTime(), from: pixel, to: pixel, move: 0)
        touch.path = [PathPoint(time: 0, point: pixel)]
        self.pressing = touch
        self.pressingColor = self.sampledColor(at: pixel)
    }

    /// The mouse moved while down. Far enough, and the press becomes a swipe.
    private func pressMoved(to point: CGPoint, viewSize: CGSize) {
        guard var touch = self.pressing, let pixel = self.videoPoint(from: point, viewSize: viewSize) else {
            return
        }

        if touch.kind != .swipe && hypot(point.x - self.pressStartPoint.x, point.y - self.pressStartPoint.y) >= self.swipeThreshold {
            touch.kind = .swipe
        }

        if touch.kind == .swipe {
            touch.to = pixel

            // The path as drawn, so the indicator and trail follow the mouse, curves and all.
            touch.path?.append(PathPoint(time: self.previewTime() - touch.start, point: pixel))
        }

        self.pressing = touch
    }

    /// The mouse went up: the touch is finished and plays out its ending.
    func pressEnded(at point: CGPoint, viewSize: CGSize) {
        self.pressMoved(to: point, viewSize: viewSize)

        guard let touch = self.pressing else {
            return
        }

        var finished = self.liveTouch(pressing: touch, now: self.previewTime())

        if finished.kind == .longPress && finished.move < self.longPressThreshold {
            finished.kind = .tap
            finished.move = 0
        }

        self.madeTouches.append(finished)
        self.madeColors.append(self.pressingColor)
        self.pressing = nil
        self.pressingColor = nil
    }

    // MARK: - Colors
    /// Samples the background under each sample touch. Call when sampling settings change.
    func updateSampledColors() {
        var colors: [RGBColor?] = []

        for touch in self.sampleTouches {
            colors.append(self.sampledColor(at: touch.from))
        }

        self.sampleColors = colors
    }

    private func sampledColor(at point: VideoPoint) -> RGBColor? {
        guard let background = self.background else {
            return nil
        }

        return ColorSampler.color(in: background, at: point, settings: self.editor.sampling)
    }

    private func colorsIfSampling(colors: [RGBColor?]) -> [RGBColor?] {
        return self.editor.sampling.enabled ? colors : []
    }

    // MARK: - Helpers
    private func previewTime() -> Double {
        return CACurrentMediaTime() - self.startTime
    }

    /// The touch being made, as it stands right now: held this long, or moved this far.
    private func liveTouch(pressing: Touch, now: Double) -> Touch {
        var touch = pressing
        touch.move = max(now - touch.start, 0)
        return touch
    }

    private func forgetFinishedTouches(now: Double) {
        let drawer = TouchDrawer(style: self.editor.style)
        var touches: [Touch] = []
        var colors: [RGBColor?] = []

        for (index, touch) in self.madeTouches.enumerated() {
            if drawer.endTime(of: touch) >= now {
                touches.append(touch)
                colors.append(self.madeColors[index])
            }
        }

        if touches.count != self.madeTouches.count {
            self.madeTouches = touches
            self.madeColors = colors
        }
    }

    /// Converts a point in the preview view (which shows the whole frame, scaled to fit) to video pixels.
    private func videoPoint(from point: CGPoint, viewSize: CGSize) -> VideoPoint? {
        guard let background = self.background, viewSize.width > 0, viewSize.height > 0 else {
            return nil
        }

        let x = point.x / viewSize.width * CGFloat(CVPixelBufferGetWidth(background))
        let y = point.y / viewSize.height * CGFloat(CVPixelBufferGetHeight(background))
        return VideoPoint(x: Double(x), y: Double(y))
    }

    private func showBlankBackground(message: String) throws {
        self.setBackground(frame: try Frames.makeBlankFrame())
        self.viewState = .noSimulator(message: message)
    }

    private func setBackground(frame: CVPixelBuffer) {
        self.background = frame
        self.sampleTouches = Self.makeSampleTouches(width: Double(CVPixelBufferGetWidth(frame)), height: Double(CVPixelBufferGetHeight(frame)))
        self.updateSampledColors()
    }

    /// A tap, a slow swipe up, a quick fling, and a tap near the tab bar.
    private static func makeSampleTouches(width: Double, height: Double) -> [Touch] {
        let centerTap = VideoPoint(x: width * 0.5, y: height * 0.42)
        let tabTap = VideoPoint(x: width * 0.3, y: height * 0.92)

        return [
            Touch(kind: .tap, start: 0.3, from: centerTap, to: centerTap, move: 0),
            Touch(kind: .swipe, start: 1.1, from: VideoPoint(x: width * 0.5, y: height * 0.75),
                  to: VideoPoint(x: width * 0.5, y: height * 0.38), move: 0.6),
            Touch(kind: .swipe, start: 2.3, from: VideoPoint(x: width * 0.62, y: height * 0.7),
                  to: VideoPoint(x: width * 0.62, y: height * 0.48), move: 0.03),
            Touch(kind: .tap, start: 3.0, from: tabTap, to: tabTap, move: 0)
        ]
    }
}
