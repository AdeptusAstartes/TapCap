//
//  SettingEffectTests.swift
//  TapCap
//
//  Created on 12/22/26.
//

import CoreVideo
import Foundation
import Testing
@testable import TapCapCore

/// Every setting the editor shows has to do something: for each preset, moving each of its controls must change at
/// least one pixel of a tap, a long press, or a swipe. A failure names the preset and the control: take the control
/// out of the preset's `settings`, or give it a `when`.
struct SettingEffectTests {

    @Test(arguments: IndicatorKind.allCases)
    func everySettingShownChangesTheDrawing(kind: IndicatorKind) throws {
        let canvas = try Canvas()

        for preset in TouchStyle.presets(kind: kind) {
            for style in self.variations(style: preset.style) {
                for control in preset.settings.flatMap(\.controls) where control.applies(to: style) {
                    #expect(try self.changesDrawing(control: control, style: style, canvas: canvas),
                            "\(control.title) (\(control.id)) does nothing on \(preset.name), with the trail \(style.trail.kind)")
                }
            }
        }
    }

    @Test(arguments: IndicatorKind.allCases)
    func everyEffectSettingShownChangesTheDrawing(kind: IndicatorKind) throws {
        let canvas = try Canvas()

        for preset in TouchStyle.presets(kind: kind) {
            for effect in Effect.offered(by: kind) {
                var style = preset.tuned(effect: effect, on: true)
                style.color = "#FF6020"

                for control in effect.type.controls where control.applies(to: style) {
                    #expect(try self.changesDrawing(control: control, style: style, canvas: canvas),
                            "\(effect.title)'s \(control.title) (\(control.id)) does nothing on \(preset.name)")
                }
            }
        }
    }

    // MARK: - Checking
    /// The preset as it is, and with everything that can be turned on turned on, once for each kind of trail, so
    /// the controls that only show then are checked too.
    private func variations(style: TouchStyle) -> [TouchStyle] {
        let full = TrailKind.allCases.map { trail in
            var full = style
            full.glowOpacity = 0.5
            full.timing.spring = true
            full.pulse.enabled = true
            full.trail.kind = trail
            full.ring.echoes.count = max(style.ring.echoes.count, 2)
            return full
        }

        // Fire has none of these.
        return style.indicator.indicator.drawsSharedParts ? [style] + full : [style]
    }

    private func changesDrawing(control: SettingControl, style: TouchStyle, canvas: Canvas) throws -> Bool {
        return try self.changes(control: control, style: style).contains { changed in
            return try canvas.differ(style, changed)
        }
    }

    /// The style with the control at each end of its range, or at each of its choices.
    private func changes(control: SettingControl, style: TouchStyle) -> [TouchStyle] {
        switch control.kind {
        case .slider(let keyPath, let range, _):
            return self.changes(style: style, keyPath: keyPath, values: [range.lowerBound, range.upperBound])

        case .stepper(let keyPath, let range):
            return self.changes(style: style, keyPath: keyPath, values: [range.lowerBound, range.upperBound])

        case .toggle(let keyPath):
            return self.changes(style: style, keyPath: keyPath, values: [false, true])

        case .trailMenu(let keyPath):
            return self.changes(style: style, keyPath: keyPath, values: TrailKind.allCases)
        }
    }

    private func changes<Value>(style: TouchStyle, keyPath: WritableKeyPath<TouchStyle, Value>, values: [Value]) -> [TouchStyle] {
        return values.map { value in
            var changed = style
            changed[keyPath: keyPath] = value
            return changed
        }
    }
}

/// Draws two styles and compares the pixels.
private struct Canvas {
    private static let size = PreviewGesture.canvasSize

    private let renderer: TouchRenderer
    private let footage: CVPixelBuffer
    private let first: CVPixelBuffer
    private let second: CVPixelBuffer
    private let touches: [Touch]

    init() throws {
        let center = VideoPoint(x: 250, y: 250)
        let low = VideoPoint(x: 250, y: 390)
        let high = VideoPoint(x: 250, y: 110)

        self.renderer = try TouchRenderer()

        // Something to bend, for the distortion effects.
        self.footage = try FrameMaker.makePatternFrame(width: Self.size, height: Self.size, gray: 0)
        self.first = try FrameMaker.makeFrame(width: Self.size, height: Self.size)
        self.second = try FrameMaker.makeFrame(width: Self.size, height: Self.size)

        // The second swipe is quicker than any style draws, for Shortest swipe.
        self.touches = [
            Touch(kind: .tap, start: 0, from: center, to: center, move: 0),
            Touch(kind: .swipe, start: 0, from: low, to: high, move: 0.35),
            Touch(kind: .swipe, start: 0, from: low, to: high, move: 0.03),
            Touch(kind: .longPress, start: 0, from: center, to: center, move: 0.8)
        ]
    }

    func differ(_ style: TouchStyle, _ other: TouchStyle) throws -> Bool {
        for touch in self.touches {
            let overlay = TouchOverlay(touches: [touch], style: style)
            let otherOverlay = TouchOverlay(touches: [touch], style: other)
            let end = max(overlay.composer.endTime(of: touch), otherOverlay.composer.endTime(of: touch))

            for time in stride(from: 0.02, through: end, by: 0.05) {
                try self.renderer.render(frame: overlay.frame(at: time), over: self.footage, into: self.first)
                try self.renderer.render(frame: otherOverlay.frame(at: time), over: self.footage, into: self.second)

                if self.pixelsDiffer() {
                    return true
                }
            }
        }

        return false
    }

    private func pixelsDiffer() -> Bool {
        CVPixelBufferLockBaseAddress(self.first, .readOnly)
        CVPixelBufferLockBaseAddress(self.second, .readOnly)

        defer {
            CVPixelBufferUnlockBaseAddress(self.first, .readOnly)
            CVPixelBufferUnlockBaseAddress(self.second, .readOnly)
        }

        guard let pixels = CVPixelBufferGetBaseAddress(self.first), let otherPixels = CVPixelBufferGetBaseAddress(self.second) else {
            return false
        }

        return memcmp(pixels, otherPixels, CVPixelBufferGetBytesPerRow(self.first) * Self.size) != 0
    }
}
