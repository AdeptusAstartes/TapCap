//
//  TouchDrawerTests.swift
//  Adept
//
//  Created on 12/15/26.
//

import CoreVideo
import Foundation
import Testing
@testable import AdeptCore

struct TouchDrawerTests {
    let classic = TouchDrawer()
    let tap = Touch(kind: .tap, start: 1, from: VideoPoint(x: 100, y: 200), to: VideoPoint(x: 100, y: 200), move: 0)

    // A Maestro fling: shorter than a frame.
    let fling = Touch(kind: .swipe, start: 2, from: VideoPoint(x: 0, y: 0), to: VideoPoint(x: 0, y: 300), move: 0.03)

    // Classic's full-size circle: the prototype's 120 px sprite with a 6 px inset on 480.
    let classicRadius: Float = 58.5

    func shapes(touch: Touch, at time: Double, drawer: TouchDrawer? = nil) -> [ShapeDraw] {
        var shapes: [ShapeDraw] = []
        (drawer ?? classic).draw(touch: touch, at: time, into: &shapes)
        return shapes
    }

    func drawer(kind: IndicatorKind) -> TouchDrawer {
        return TouchDrawer(style: TouchStyle.tuned(kind: kind))
    }

    // MARK: - Classic matches the Python prototype
    @Test func shapeLayoutMatchesTheShader() {
        #expect(MemoryLayout<ShapeDraw>.stride == 80)
        #expect(MemoryLayout<ShapeDraw>.offset(of: \.fill) == 32)
        #expect(MemoryLayout<ShapeDraw>.offset(of: \.tailOpacity) == 64)
    }

    @Test func tapEndsWhenTheRippleDoes() {

        // max(hold 0.2 + fade 0.22, ripple delay 0.05 + length 0.45) = 0.5
        #expect(abs(classic.endTime(of: tap) - 1.5) < 1e-9)
        #expect(shapes(touch: tap, at: 0.999).isEmpty)
        #expect(shapes(touch: tap, at: 1.501).isEmpty)
    }

    @Test func tapPopsInFromSixtyPercent() throws {
        let circle = try #require(shapes(touch: tap, at: 1).last)

        #expect(abs(circle.outerRadius - classicRadius * 0.6) < 0.001)
        #expect(abs(circle.fill.w - Float(95.0 / 255.0)) < 0.001)
        #expect(circle.center == SIMD2<Float>(100, 200))
    }

    @Test func tapIsFullSizeAndOpaqueWhileHeld() throws {

        // At 0.15 s: popped in, not fading yet, and the ripple (from 0.05 s) is under the circle.
        let drawn = shapes(touch: tap, at: 1.15)
        #expect(drawn.count == 2)

        let circle = try #require(drawn.last)
        #expect(abs(circle.outerRadius - classicRadius) < 0.001)
        #expect(abs(circle.strokeWidth - 5) < 0.001)
        #expect(abs(circle.stroke.w - Float(235.0 / 255.0)) < 0.001)
    }

    @Test func tapFadesAfterTheHold() throws {

        // Halfway through the fade: half opacity, swollen by half of 15%.
        let circle = try #require(shapes(touch: tap, at: 1 + 0.2 + 0.11).last)
        #expect(abs(circle.stroke.w - Float(235.0 / 255.0 * 0.5)) < 0.001)
        #expect(abs(circle.outerRadius - classicRadius * 1.075) < 0.001)
    }

    @Test func flingIsDrawnOverTheMinimumTime() {

        // 0.03 s is stretched to 0.12 s, so halfway is at 0.06 s.
        let point = classic.position(of: fling, at: 2.06)
        #expect(abs(point.y - 150) < 1e-9)
        #expect(abs(classic.endTime(of: fling) - (2 + 0.12 + 0.22)) < 1e-9)
    }

    @Test func swipeLeavesGhostsBehindTheFinger() throws {
        let drawn = shapes(touch: fling, at: 2.1)
        let finger = try #require(drawn.last)
        #expect(drawn.count > 1)

        for ghost in drawn.dropLast() {
            #expect(ghost.center.y < finger.center.y)
            #expect(ghost.outerRadius < finger.outerRadius)
        }
    }

    // MARK: - Other indicators
    @Test func ringBurstThinsAsItGrows() throws {
        let burst = drawer(kind: .ringBurst)
        let early = try #require(shapes(touch: tap, at: 1.06, drawer: burst).last)
        let late = try #require(shapes(touch: tap, at: 1.3, drawer: burst).last)

        #expect(late.outerRadius > early.outerRadius)
        #expect(late.strokeWidth < early.strokeWidth)

        // A dot at first: the stroke is most of the radius.
        let first = try #require(shapes(touch: tap, at: 1.005, drawer: burst).last)
        #expect(first.strokeWidth > first.outerRadius * 0.9)

        // About 0.45 s in total, with no hold.
        #expect(abs(burst.endTime(of: tap) - 1.45) < 1e-9)
    }

    @Test func ringBurstFollowsASwipeThenBurstsWhereItLifts() throws {
        let burst = drawer(kind: .ringBurst)
        let moving = try #require(shapes(touch: fling, at: 2.06, drawer: burst).last)
        #expect(moving.strokeWidth == 0)

        let bursting = try #require(shapes(touch: fling, at: 2.2, drawer: burst).last)
        #expect(bursting.center == SIMD2<Float>(0, 300))
        #expect(bursting.strokeWidth > 0)
    }

    @Test func sonarSendsRingsOneAfterAnother() {
        let sonar = drawer(kind: .sonar)
        #expect(shapes(touch: tap, at: 1.05, drawer: sonar).count == 1)
        #expect(shapes(touch: tap, at: 1.3, drawer: sonar).count == 4)
    }

    @Test func haloHasNoHardEdge() throws {
        let halo = try #require(shapes(touch: tap, at: 1.1, drawer: drawer(kind: .halo)).last)
        #expect(halo.softness > 10)
        #expect(halo.innerSoftness > 10)
        #expect(halo.stroke.w < 0.5)
    }

    @Test func springOvershootsThenSettles() {
        var timing = Timing()
        timing.spring = true

        #expect(abs(classic.appearScale(age: 0, timing: timing) - 0.6) < 1e-9)
        #expect(classic.appearScale(age: timing.popIn, timing: timing) > 1.1)
        #expect(abs(classic.appearScale(age: timing.popIn * 6, timing: timing) - 1) < 0.01)
    }

    @Test func lineTrailTapersBackToTheTail() throws {
        var style = TouchStyle()
        style.trail.kind = .line
        let drawn = shapes(touch: fling, at: 2.1, drawer: TouchDrawer(style: style))
        let line = try #require(drawn.first)

        #expect(line.tail.y < line.center.y)
        #expect(line.tailRadius < line.outerRadius)
    }

    @Test func drawnSwipesFollowTheirPathAndTrailBendsWithIt() throws {

        // Down, then sharply right: an L drawn over 0.4 s.
        var drag = Touch(kind: .swipe, start: 0, from: VideoPoint(x: 0, y: 0), to: VideoPoint(x: 200, y: 200), move: 0.4)
        drag.path = [
            PathPoint(time: 0, point: VideoPoint(x: 0, y: 0)),
            PathPoint(time: 0.2, point: VideoPoint(x: 0, y: 200)),
            PathPoint(time: 0.4, point: VideoPoint(x: 200, y: 200))
        ]

        #expect(self.classic.position(of: drag, at: 0.1) == VideoPoint(x: 0, y: 100))
        let secondLeg = self.classic.position(of: drag, at: 0.3)
        #expect(abs(secondLeg.x - 100) < 1e-6 && secondLeg.y == 200)

        var style = TouchStyle()
        style.trail.kind = .line
        style.trail.length = 0.3
        let pieces = self.shapes(touch: drag, at: 0.35, drawer: TouchDrawer(style: style)).dropLast()

        // Some trail pieces run down the first leg (x stays 0), some along the second (y stays 200).
        var onFirstLeg = false
        var onSecondLeg = false

        for piece in pieces {
            if piece.tail.x == 0 && piece.center.x == 0 {
                onFirstLeg = true
            }

            if piece.tail.y == 200 && piece.center.y == 200 && piece.center.x > 0 {
                onSecondLeg = true
            }
        }

        #expect(onFirstLeg && onSecondLeg)
    }

    @Test func everyStyleDrawsEveryKindOfTouch() {
        for kind in IndicatorKind.allCases {
            let styleDrawer = drawer(kind: kind)
            #expect(!shapes(touch: tap, at: 1.1, drawer: styleDrawer).isEmpty, "\(kind.title) tap")
            #expect(!shapes(touch: fling, at: 2.06, drawer: styleDrawer).isEmpty, "\(kind.title) swipe")
        }
    }

    @Test func sampledColorReplacesTheStyleColor() throws {
        var shapes: [ShapeDraw] = []
        classic.draw(touch: tap, color: RGBColor(red: 1, green: 0.8, blue: 0), at: 1.15, into: &shapes)
        let circle = try #require(shapes.last)

        // Premultiplied yellow: blue stays 0, opacity is still the style's.
        #expect(circle.stroke.z == 0)
        #expect(abs(circle.stroke.w - Float(235.0 / 255.0)) < 0.001)
    }

    // MARK: - Touches and colors
    @Test func touchesComeFromTheLogInsideTheRecording() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        let events = [
            DriverLogEvent(time: start.addingTimeInterval(-1), processID: 1, kind: .tap(ScreenPoint(x: 1, y: 1))),
            DriverLogEvent(time: start.addingTimeInterval(2.5), processID: 1, kind: .tap(ScreenPoint(x: 329, y: 822))),
            DriverLogEvent(time: start.addingTimeInterval(3), processID: 1, kind: .textInput("A")),
            DriverLogEvent(time: start.addingTimeInterval(11), processID: 1, kind: .tap(ScreenPoint(x: 1, y: 1)))
        ]

        let touches = Touch.touches(from: events, recordingStart: start, duration: 10, scale: 3)
        #expect(touches == [Touch(kind: .tap, start: 2.5, from: VideoPoint(x: 987, y: 2466), to: VideoPoint(x: 987, y: 2466), move: 0)])
    }

    @Test func colorsRoundTripAsHex() throws {
        let color = try #require(RGBColor(hex: "#0A84FF"))
        #expect(color.hex == "#0A84FF")
        #expect(RGBColor(hex: "blue") == nil)
    }

    @Test func samplerFindsTheVividColorAndSkipsGray() throws {

        // Dark gray, with a few bright blue "text" pixels near the touch.
        let frame = try Pixels.makeBuffer(width: 64, height: 64, gray: 30)
        CVPixelBufferLockBaseAddress(frame, [])
        let rowBytes = CVPixelBufferGetBytesPerRow(frame)
        let base = CVPixelBufferGetBaseAddress(frame)!.assumingMemoryBound(to: UInt8.self)

        for x in 30..<34 {
            let pixel = base + 32 * rowBytes + x * 4
            pixel[0] = 255
            pixel[1] = 132
            pixel[2] = 10
        }

        CVPixelBufferUnlockBaseAddress(frame, [])

        let settings = ColorSampling()
        let blue = try #require(ColorSampler.color(in: frame, at: VideoPoint(x: 32, y: 32), settings: settings))
        #expect(blue.hex == "#0A84FF")

        let grayFrame = try Pixels.makeBuffer(width: 64, height: 64, gray: 200)
        #expect(ColorSampler.color(in: grayFrame, at: VideoPoint(x: 32, y: 32), settings: settings) == nil)
    }
}

struct StylePresetTests {

    @Test func everyStyleStartsWithItsTunedPreset() {
        for kind in IndicatorKind.allCases {
            let presets = TouchStyle.presets(kind: kind)
            #expect(presets.first?.style == TouchStyle.tuned(kind: kind))
            #expect(presets.count >= 3)
            let ids = presets.map { preset in
                return preset.id
            }
            #expect(Set(ids).count == presets.count)

            for preset in presets {
                #expect(preset.style.indicator == kind)
            }
        }
    }

    @Test func presetsKeepColorAndSizeAndAreRecognized() {
        let bold = TouchStyle.presets(kind: .ring)[2]
        var style = bold.applied(color: "#FF0000", size: 200)

        #expect(style.color == "#FF0000")
        #expect(style.size == 200)
        #expect(style.preset?.name == "Bold")

        style.timing.hold = 0.9
        #expect(style.preset == nil)
    }

    @Test func presetsLookDifferent() {
        for kind in IndicatorKind.allCases {
            let presets = TouchStyle.presets(kind: kind)

            for (index, preset) in presets.enumerated() {
                for other in presets[(index + 1)...] {
                    #expect(preset.style != other.style)
                }
            }
        }
    }
}
