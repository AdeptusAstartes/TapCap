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
/// a long press). During a take it shows the test's touches.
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

    private let editor: StyleEditorViewModel
    private let settings: SettingsViewModel
    private let simulatorManager = SimulatorManager()
    private let startTime = CACurrentMediaTime()

    // The simulator showing, live.
    @ObservationIgnored private var screen: SimulatorScreen?
    private var udid: String?

    /// Following a take: the view runs the live view delay behind the simulator, and the take's
    /// touches are drawn at the moments they happened.
    private(set) var isFollowingTake = false

    /// The live view delay for the take being followed, in seconds.
    private(set) var delay = SettingsViewModel.defaultLiveViewDelay

    /// Touches in the last take that reached Adept later than the delay, so they were drawn late
    /// in the live view (never in the videos).
    private(set) var lateTouches = 0

    /// Whether the take being followed is made by hand in the Simulator.
    private(set) var isManualTake = false

    @ObservationIgnored private var history: ScreenHistory?
    @ObservationIgnored private var recordingStart: Date?
    @ObservationIgnored private var takeTouches: [Touch] = []

    // Where each take touch is in `takeTouches`, by its ID.
    @ObservationIgnored private var takeTouchIndexes: [Int: Int] = [:]

    // Touches made with the mouse, timed from `startTime`.
    @ObservationIgnored private var mouseTouches = MouseTouches()

    init(editor: StyleEditorViewModel, settings: SettingsViewModel) {
        self.editor = editor
        self.settings = settings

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

    /// The simulator showing, for the pane's header: "iPhone 18 Pro" or "iPhone 18 Pro (still)".
    var deviceName: String? {
        guard case .ready(let name, let live) = self.viewState else {
            return nil
        }

        return live ? name : "\(name) (still)"
    }

    /// The delay, for showing: "0.25 s".
    var delayText: String {
        return "\(self.delay.formatted(.number.precision(.fractionLength(0...2)))) s"
    }

    /// How the view relates to the simulator during a take.
    var followingText: String {
        if self.delay == 0 {
            return "No live view delay: the simulator shows as it is, and each touch is drawn when it reaches Adept, a little after it happened."
        }

        if self.isManualTake {
            return "Make your touches in the Simulator window. This view shows them \(self.delayText) later, drawn in your style."
        }

        return "This view runs \(self.delayText) behind the simulator, so every touch shows exactly when it happened."
    }

    /// What happened to touches that arrived after the delay, or nil if none did.
    var lateTouchesText: String? {
        if self.lateTouches == 0 {
            return nil
        }

        let touches = self.lateTouches == 1 ? "1 touch" : "\(self.lateTouches) touches"
        let drawn = self.lateTouches == 1 ? "it was" : "they were"
        return "\(touches) reached Adept later than the live view delay (\(self.delayText)), so \(drawn) drawn late here. Your videos aren't affected. You can raise the delay in Settings."
    }

    var statusText: String {
        switch self.viewState {
        case .loading:
            return "Getting the simulator's screen…"

        case .ready(_, let live):
            let instructions = "Click to tap, drag to swipe, hold for a long press."
            return live ? instructions : "A still: \(self.liveError ?? "it can't be shown live"). \(instructions)"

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
    func beginTake(manual: Bool) {
        self.isFollowingTake = true
        self.isManualTake = manual
        self.delay = self.settings.liveViewDelay
        self.lateTouches = 0
        self.recordingStart = nil
        self.takeTouches = []
        self.takeTouchIndexes = [:]

        // With no delay there's nothing to keep: the view shows the simulator as it is.
        if self.delay > 0, let renderer = RenderManager.shared.renderer {
            self.history = ScreenHistory(renderer: renderer, delay: self.delay)
        }
    }

    /// The moment recording began, which the touches' times count from.
    func recordingStarted(at time: Date) {
        self.recordingStart = time
    }

    /// A touch the test made, as read so far. It's drawn at the moment it happened; a touch
    /// that arrives again with the same ID (a swipe as it moves) replaces what was read before.
    func showTakeTouch(touch: Touch, id: Int) {
        if let index = self.takeTouchIndexes[id] {
            self.takeTouches[index] = touch
        } else {
            self.takeTouchIndexes[id] = self.takeTouches.count
            self.takeTouches.append(touch)

            // Arriving after its moment was already shown, it's drawn late. (With no delay every
            // touch is, by choice, so that isn't reported.)
            if self.delay > 0, let start = self.recordingStart, Date().timeIntervalSince(start.addingTimeInterval(touch.start)) > self.delay {
                self.lateTouches += 1
            }
        }
    }

    /// The note about late touches has been read.
    func dismissLateTouches() {
        self.lateTouches = 0
    }

    /// The take is over: back to the simulator as it is now.
    func endTake() {
        self.isFollowingTake = false
        self.history = nil
        self.recordingStart = nil
        self.takeTouches = []
        self.takeTouchIndexes = [:]
    }

    func canvasSize() -> CGSize? {
        guard self.isFollowingTake, let screen = self.screen else {
            return nil
        }

        return screen.size
    }

    func currentFrame() -> CVPixelBuffer? {
        if self.isFollowingTake, let screen = self.screen, let live = screen.currentFrame(), let history = self.history {
            let now = Date()
            history.record(frame: live, at: now)
            return history.frame(at: now.addingTimeInterval(-self.delay)) ?? live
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

    /// The touches to draw right now.
    func currentTouches() -> TouchFrame {
        if self.isFollowingTake {
            guard let start = self.recordingStart else {
                return TouchFrame()
            }

            let shownTime = Date().addingTimeInterval(-self.delay).timeIntervalSince(start)
            return TouchOverlay(touches: self.takeTouches, style: self.editor.style).frame(at: shownTime)
        }

        let now = self.previewTime()
        let style = self.editor.style
        let touches = self.mouseTouches.touches(at: now, style: style)
        return TouchOverlay(touches: touches, style: style).frame(at: now)
    }

    // MARK: - Mouse touches
    /// The mouse went down or moved, at a point in the view. The first call starts the touch where the
    /// mouse went down.
    func pressChanged(start: CGPoint, current: CGPoint, viewSize: CGSize) {
        if !self.mouseTouches.isPressing {
            self.press(at: start, viewSize: viewSize)
        }

        self.press(at: current, viewSize: viewSize)
    }

    /// The mouse went up.
    func pressEnded(at point: CGPoint, viewSize: CGSize) {
        guard self.mouseTouches.isPressing else {
            return
        }

        self.press(at: point, viewSize: viewSize)
        self.mouseTouches.released(time: self.previewTime())
    }

    private func press(at point: CGPoint, viewSize: CGSize) {
        if let pixel = self.videoPoint(from: point, viewSize: viewSize) {
            self.mouseTouches.pressed(at: pixel, viewPoint: point, time: self.previewTime())
        }
    }

    // MARK: - Helpers
    private func previewTime() -> Double {
        return CACurrentMediaTime() - self.startTime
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
        self.setBackground(frame: try FrameMaker.makeBlankFrame())
        self.viewState = .noSimulator(message: message)
    }

    private func setBackground(frame: CVPixelBuffer) {
        self.background = frame
    }
}
