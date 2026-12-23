//
//  TouchLogRecognizer.swift
//  TapCap
//
//  Created on 12/16/26.
//

#if DEBUG
import os
import UIKit

/// Sees every touch in the window without ever recognizing, delaying, or blocking anything.
final class TouchLogRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private static let logger = Logger(subsystem: "com.example.gestures", category: "Touches")

    // UITouch.timestamp and systemUptime share a clock, so this puts touches on the wall clock. Read once: read for each
    // line, it varies a little, and a finger's last move could then seem to come after it lifted, like a new touch.
    private let wallOffset = Date().timeIntervalSince1970 - ProcessInfo.processInfo.systemUptime

    private var ids: [ObjectIdentifier: Int] = [:]
    private var nextID = 1

    init() {
        super.init(target: nil, action: nil)
        self.cancelsTouchesInView = false
        self.delaysTouchesBegan = false
        self.delaysTouchesEnded = false
        self.delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        self.log(touches: touches, phase: "began")
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        self.log(touches: touches, phase: "moved")
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        self.log(touches: touches, phase: "ended")
        self.finishIfDone(event: event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        self.log(touches: touches, phase: "cancelled")
        self.finishIfDone(event: event)
    }

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
        false
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool {
        false
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }

    private func log(touches: Set<UITouch>, phase: String) {
        guard let window = self.view as? UIWindow else {
            return
        }

        let fixed = window.screen.fixedCoordinateSpace
        let orientation = TouchLogRecognizer.name(orientation: window.windowScene?.effectiveGeometry.interfaceOrientation ?? .unknown)

        // Several fingers that change together are logged in a stable order.
        let sorted = touches.sorted { left, right in
            self.id(touch: left) < self.id(touch: right)
        }
        for touch in sorted {
            let id = self.id(touch: touch)
            let point = touch.location(in: window)
            let portrait = window.coordinateSpace.convert(point, to: fixed)
            let line = String(
                format: "touch phase=%@ id=%d x=%.1f y=%.1f portraitX=%.1f portraitY=%.1f uptime=%.6f wall=%.6f orientation=%@",
                phase, id, point.x, point.y, portrait.x, portrait.y, touch.timestamp, touch.timestamp + self.wallOffset, orientation
            )
            TouchLogRecognizer.logger.log("\(line, privacy: .public)")

            if phase == "ended" || phase == "cancelled" {
                self.ids[ObjectIdentifier(touch)] = nil
            }
        }
    }

    /// A small number per finger, kept from its first touch to its last.
    private func id(touch: UITouch) -> Int {
        let key = ObjectIdentifier(touch)
        if let id = self.ids[key] {
            return id
        }

        let id = self.nextID
        self.nextID += 1
        self.ids[key] = id
        return id
    }

    /// Resets once no finger is left down, so the recognizer is ready for the next touch.
    private func finishIfDone(event: UIEvent) {
        let stillDown = event.allTouches?.contains { touch in
            touch.phase != .ended && touch.phase != .cancelled
        } ?? false
        if !stillDown {
            self.state = .failed
        }
    }

    private static func name(orientation: UIInterfaceOrientation) -> String {
        switch orientation {
        case .portrait:
            "portrait"
        case .portraitUpsideDown:
            "portraitUpsideDown"
        case .landscapeLeft:
            "landscapeLeft"
        case .landscapeRight:
            "landscapeRight"
        default:
            "unknown"
        }
    }
}
#endif
