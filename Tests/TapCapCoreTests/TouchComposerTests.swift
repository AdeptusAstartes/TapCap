//
//  TouchComposerTests.swift
//  TapCap
//
//  Created on 12/15/26.
//

import CoreVideo
import Foundation
import Testing
@testable import TapCapCore

struct TouchComposerTests {
    let filled = TouchComposer()
    let tap = Touch(kind: .tap, start: 1, from: VideoPoint(x: 100, y: 200), to: VideoPoint(x: 100, y: 200), move: 0)

    // A Maestro fling: shorter than a frame.
    let fling = Touch(kind: .swipe, start: 2, from: VideoPoint(x: 0, y: 0), to: VideoPoint(x: 0, y: 300), move: 0.03)

    // Filled's full-size circle: the prototype's 120 px sprite with a 6 px inset on 480.
    let filledRadius: Float = 58.5

    func shapes(touch: Touch, at time: Double, composer: TouchComposer? = nil) -> [ShapeDraw] {
        return self.frame(touch: touch, at: time, composer: composer).shapes
    }

    func frame(touch: Touch, at time: Double, composer: TouchComposer? = nil) -> TouchFrame {
        var frame = TouchFrame()
        (composer ?? filled).draw(touch: touch, at: time, into: &frame)
        return frame
    }

    func composer(kind: IndicatorKind) -> TouchComposer {
        return TouchComposer(style: TouchStyle.tuned(kind: kind))
    }

    /// Ring's Pop: a dot that opens into a ring.
    func popComposer() throws -> TouchComposer {
        return TouchComposer(style: try ringPreset(name: "Pop").style)
    }

    // MARK: - Filled matches the Python prototype
    /// Each preset has its own tuning of each effect, and changing one of its settings doesn't lose it.
    @Test func aChangedPresetKeepsItsTuningOfEffects() throws {
        let preset = try #require(TouchStyle.presets(kind: .ring).first { preset in
            return preset.effects.neon != Neon()
        })

        var style = preset.applied(keeping: TouchStyle())
        style.fillOpacity = 0.123
        #expect(style.preset == nil)

        var tuned = preset.effects.neon
        tuned.enabled = true
        #expect(style.turning(effect: .neon, on: true).effects.neon == tuned)
    }

    @Test func shapeLayoutMatchesTheShader() {
        #expect(MemoryLayout<ShapeDraw>.stride == 128)
        #expect(MemoryLayout<ShapeDraw>.offset(of: \.fill) == 32)
        #expect(MemoryLayout<ShapeDraw>.offset(of: \.tailOpacity) == 64)
        #expect(MemoryLayout<FireDraw>.stride == 48)
        #expect(MemoryLayout<FireTrailDraw>.stride == 40)
        #expect(MemoryLayout<RippleDraw>.stride == 32)
        #expect(MemoryLayout<GlassDraw>.stride == 32)
        #expect(MemoryLayout<DentDraw>.stride == 24)
        #expect(MemoryLayout<ShockwaveDraw>.stride == 32)
        #expect(MemoryLayout<SmearDraw>.stride == 40)
        #expect(MemoryLayout<SmearDraw>.offset(of: \.head) == 16)
        #expect(MemoryLayout<GlitchDraw>.stride == 40)
    }

    // MARK: - Fire
    @Test func fireIsOneRingThatFollowsTheFinger() throws {
        let fire = composer(kind: .fire)
        let settings = fire.style.fire

        // A tap lifts after the hold, the fronts take the travel time; the ring burns out after
        // the later of the two, plus the dwell.
        let burnStart = max(0.2, settings.travel) + settings.dwell
        #expect(abs(fire.endTime(of: tap) - (1 + burnStart + settings.burnout)) < 1e-9)

        let burning = frame(touch: tap, at: 1.3, composer: fire)
        #expect(burning.shapes.isEmpty)
        let ring = try #require(burning.fires.first)
        #expect(burning.fires.count == 1)
        #expect(ring.center == SIMD2<Float>(100, 200))
        #expect(ring.radius == Float(fire.style.touchSize / 2))
        #expect(abs(ring.age - 0.3) < 1e-6)

        let swiping = frame(touch: fling, at: 2.06, composer: fire)
        let moving = try #require(swiping.fires.first)
        #expect(moving.center == SIMD2<Float>(0, 150))

        // A swipe leaves a trail along its path, hottest at the finger.
        let trail = try #require(swiping.fireTrails.first)
        #expect(trail.count == UInt32(swiping.trailPoints.count))
        let newest = try #require(swiping.trailPoints.last)
        let oldest = try #require(swiping.trailPoints.first)
        #expect(newest.y == 150)
        #expect(oldest.z < newest.z)
        #expect(frame(touch: tap, at: 1.3, composer: fire).fireTrails.isEmpty)
    }

    @Test func tapEndsWhenThePulseDoes() {

        // max(hold 0.2 + fade 0.22, pulse delay 0.05 + length 0.45) = 0.5
        #expect(abs(filled.endTime(of: tap) - 1.5) < 1e-9)
        #expect(shapes(touch: tap, at: 0.999).isEmpty)
        #expect(shapes(touch: tap, at: 1.501).isEmpty)
    }

    @Test func tapPopsInFromSixtyPercent() throws {
        let circle = try #require(shapes(touch: tap, at: 1).last)

        #expect(abs(circle.outerRadius - filledRadius * 0.6) < 0.001)
        #expect(abs(circle.fill.w - Float(95.0 / 255.0)) < 0.001)
        #expect(circle.center == SIMD2<Float>(100, 200))
    }

    @Test func tapIsFullSizeAndOpaqueWhileHeld() throws {

        // At 0.15 s: popped in, not fading yet, and the pulse (from 0.05 s) is under the circle.
        let drawn = shapes(touch: tap, at: 1.15)
        #expect(drawn.count == 2)

        let circle = try #require(drawn.last)
        #expect(abs(circle.outerRadius - filledRadius) < 0.001)
        #expect(abs(circle.strokeWidth - 5) < 0.001)
        #expect(abs(circle.stroke.w - Float(235.0 / 255.0)) < 0.001)
    }

    @Test func tapFadesAfterTheHold() throws {

        // Halfway through the fade: half opacity, swollen by half of 15%.
        let circle = try #require(shapes(touch: tap, at: 1 + 0.2 + 0.11).last)
        #expect(abs(circle.stroke.w - Float(235.0 / 255.0 * 0.5)) < 0.001)
        #expect(abs(circle.outerRadius - filledRadius * 1.075) < 0.001)
    }

    @Test func flingIsDrawnOverTheMinimumTime() {

        // 0.03 s is stretched to 0.12 s, so halfway is at 0.06 s.
        let point = filled.position(of: fling, at: 2.06)
        #expect(abs(point.y - 150) < 1e-9)
        #expect(abs(filled.endTime(of: fling) - (2 + 0.12 + 0.22)) < 1e-9)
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
    @Test func aDotOpensIntoARingThatThinsAsItGrows() throws {
        let pop = try self.popComposer()
        let early = try #require(shapes(touch: tap, at: 1.06, composer: pop).last)
        let late = try #require(shapes(touch: tap, at: 1.3, composer: pop).last)

        #expect(late.outerRadius > early.outerRadius)
        #expect(late.strokeWidth < early.strokeWidth)

        // A dot at first: the stroke is most of the radius.
        let first = try #require(shapes(touch: tap, at: 1.005, composer: pop).last)
        #expect(first.strokeWidth > first.outerRadius * 0.9)

        // About 0.45 s in total, with no hold.
        #expect(abs(pop.endTime(of: tap) - 1.45) < 1e-9)
    }

    @Test func aDotFollowsASwipeThenOpensWhereItLifts() throws {
        let pop = try self.popComposer()
        let moving = try #require(shapes(touch: fling, at: 2.06, composer: pop).last)

        // Still a dot: a ring whose outline fills it.
        #expect(moving.strokeWidth >= moving.outerRadius)

        let opening = try #require(shapes(touch: fling, at: 2.2, composer: pop).last)
        #expect(opening.center == SIMD2<Float>(0, 300))
        #expect(opening.strokeWidth > 0)
    }

    @Test func echoesAreSentOneAfterAnother() throws {
        var style = try ringPreset(name: "Ping").style
        style.ring.echoes.count = 4
        style.ring.echoes.interval = 0.1
        let echoes = TouchComposer(style: style)
        #expect(shapes(touch: tap, at: 1.05, composer: echoes).count == 1)
        #expect(shapes(touch: tap, at: 1.3, composer: echoes).count == 4)
    }

    @Test func aSoftRingHasNoHardEdge() throws {
        let halo = try ringPreset(name: "Halo")
        let band = try #require(shapes(touch: tap, at: 1.1, composer: TouchComposer(style: halo.style)).last)
        #expect(band.softness > 1)
        #expect(band.innerSoftness > 1)
        #expect(band.fill.w == 0)
    }

    @Test func aDiscHasNoOutline() throws {
        for preset in TouchStyle.presets(kind: .disc) {
            let disc = try #require(shapes(touch: tap, at: 1.1, composer: TouchComposer(style: preset.style)).last)
            #expect(disc.strokeWidth == 0)
            #expect(disc.stroke == .zero)
            #expect(disc.fill.w > 0)
        }
    }

    @Test func springOvershootsThenSettles() {
        var timing = Timing()
        timing.spring = true

        #expect(abs(filled.appearScale(age: 0, timing: timing) - 0.6) < 1e-9)
        #expect(filled.appearScale(age: timing.popIn, timing: timing) > 1.1)
        #expect(abs(filled.appearScale(age: timing.popIn * 6, timing: timing) - 1) < 0.01)
    }

    @Test func lineTrailTapersBackToTheTail() throws {
        var style = TouchStyle()
        style.trail.kind = .line
        let drawn = shapes(touch: fling, at: 2.1, composer: TouchComposer(style: style))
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

        #expect(self.filled.position(of: drag, at: 0.1) == VideoPoint(x: 0, y: 100))
        let secondLeg = self.filled.position(of: drag, at: 0.3)
        #expect(abs(secondLeg.x - 100) < 1e-6 && secondLeg.y == 200)

        var style = TouchStyle()
        style.trail.kind = .line
        style.trail.length = 0.3
        let pieces = self.shapes(touch: drag, at: 0.35, composer: TouchComposer(style: style)).dropLast()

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
            let styleComposer = composer(kind: kind)
            #expect(!frame(touch: tap, at: 1.1, composer: styleComposer).isEmpty, "\(kind.title) tap")
            #expect(!frame(touch: fling, at: 2.06, composer: styleComposer).isEmpty, "\(kind.title) swipe")
        }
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

        let touches = Touch.touches(from: events, recordingStart: start, duration: 10, scale: 3, screen: CGSize(width: 1206, height: 2622))
        #expect(touches == [Touch(kind: .tap, start: 2.5, from: VideoPoint(x: 987, y: 2466), to: VideoPoint(x: 987, y: 2466), move: 0)])
    }

    @Test func colorsRoundTripAsHex() throws {
        let color = try #require(RGBColor(hex: "#0A84FF"))
        #expect(color.hex == "#0A84FF")
        #expect(RGBColor(hex: "blue") == nil)
    }
}

struct StylePresetTests {

    @Test func everyStylesOwnLookIsAPreset() {
        for kind in IndicatorKind.allCases {
            let presets = TouchStyle.presets(kind: kind)
            let own = presets.first { preset in
                return preset.style == TouchStyle.tuned(kind: kind)
            }
            #expect(own != nil)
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

    @Test func presetsKeepColorAndSizeAndAreRecognized() throws {
        let bold = try ringPreset(name: "Bold")
        var current = TouchStyle()
        current.color = "#FF0000"
        current.touchSize = 200
        var style = bold.applied(keeping: current)

        #expect(style.color == "#FF0000")
        #expect(style.touchSize == 200)
        #expect(style.preset?.name == "Bold")

        style.timing.hold = 0.9
        #expect(style.preset == nil)
    }

    @Test func effectsSurviveSwitchingPresetsWithEachPresetsTuning() throws {
        let bold = try ringPreset(name: "Bold")
        let outline = try ringPreset(name: "Outline Burst")
        let neonBold = bold.tuned(effect: .neon, on: true)

        #expect(neonBold.effects.neon.enabled)
        #expect(neonBold.preset?.name == "Bold")

        let neonOutline = outline.applied(keeping: neonBold)
        #expect(neonOutline.effects.neon.enabled)
        #expect(neonOutline.effects.neon.bloom == outline.effects.neon.bloom)
        #expect(neonOutline.effects.neon.core == outline.effects.neon.core)
        #expect(neonOutline.preset?.name == "Outline Burst")

        let flat = outline.applied(keeping: outline.style)
        #expect(!flat.effects.neon.enabled)
    }

    static func shapes(touch: Touch, at time: Double, composer: TouchComposer) -> [ShapeDraw] {
        var frame = TouchFrame()
        composer.draw(touch: touch, at: time, into: &frame)
        return frame.shapes
    }

    @Test func sparksFlyOnlyWhereOffered() throws {
        let tap = Touch(kind: .tap, start: 1, from: VideoPoint(x: 100, y: 100), to: VideoPoint(x: 100, y: 100), move: 0)
        var style = try ringPreset(name: "Filled Burst").tuned(effect: .sparks, on: true)
        let flat = try ringPreset(name: "Filled Burst").style
        let withSparks = Self.shapes(touch: tap, at: 1.15, composer: TouchComposer(style: style))
        let without = Self.shapes(touch: tap, at: 1.15, composer: TouchComposer(style: flat))

        #expect(withSparks.count >= without.count + 10)

        // A swipe streams them off the finger as it moves.
        let swipe = Touch(kind: .swipe, start: 3, from: VideoPoint(x: 100, y: 400), to: VideoPoint(x: 100, y: 100), move: 0.4)
        let streaming = Self.shapes(touch: swipe, at: 3.3, composer: TouchComposer(style: style))
        let plain = Self.shapes(touch: swipe, at: 3.3, composer: TouchComposer(style: flat))
        #expect(streaming.count >= plain.count + 10)

        // Disc doesn't offer Sparks, so a stray setting draws nothing.
        style.indicator = .disc
        #expect(!style.isOn(effect: .sparks))
    }

    @Test func chargeGathersWhileHeldThenFlashes() throws {
        let press = Touch(kind: .longPress, start: 1, from: VideoPoint(x: 100, y: 100), to: VideoPoint(x: 100, y: 100), move: 1)
        let preset = try ringPreset(name: "Filled Burst")
        let charged = TouchComposer(style: preset.tuned(effect: .charge, on: true))
        let plain = TouchComposer(style: preset.style)

        // Held: the light and its motes.
        #expect(Self.shapes(touch: press, at: 1.8, composer: charged).count > Self.shapes(touch: press, at: 1.8, composer: plain).count + 5)

        // Lifted: the flash outlasts the plain ring's fade.
        #expect(charged.endTime(of: press) >= plain.endTime(of: press))
        #expect(!Self.shapes(touch: press, at: 2.1, composer: charged).isEmpty)

        // Taps charge too, in their brief hold; swipes don't.
        let tap = Touch(kind: .tap, start: 1, from: VideoPoint(x: 100, y: 100), to: VideoPoint(x: 100, y: 100), move: 0)
        #expect(Self.shapes(touch: tap, at: 1.1, composer: charged).count > Self.shapes(touch: tap, at: 1.1, composer: plain).count)
        let swipe = Touch(kind: .swipe, start: 1, from: VideoPoint(x: 100, y: 400), to: VideoPoint(x: 100, y: 100), move: 0.4)
        #expect(Self.shapes(touch: swipe, at: 1.2, composer: charged).count == Self.shapes(touch: swipe, at: 1.2, composer: plain).count)
    }

    @Test func prismPaintsRedForTheShaderAndGlintTwinkles() throws {
        let tap = Touch(kind: .tap, start: 1, from: VideoPoint(x: 100, y: 100), to: VideoPoint(x: 100, y: 100), move: 0)
        var style = try ringPreset(name: "Filled Burst").tuned(effect: .prism, on: true)
        style = style.turning(effect: .glint, on: true)
        style.color = "#00FF00"
        let shapes = Self.shapes(touch: tap, at: 1.15, composer: TouchComposer(style: style))
        let ring = shapes.first { shape in
            return shape.prism > 0 && shape.stroke.w > 0
        }

        #expect(ring?.stroke.x == ring?.stroke.w)
        #expect(ring?.stroke.y == 0)

        // The glint's eight arms and its heart.
        #expect(shapes.count >= 9 + 2)
    }

    @Test func everyDistortionHappensAtTheRightMoments() throws {
        let tap = Touch(kind: .tap, start: 1, from: VideoPoint(x: 300, y: 300), to: VideoPoint(x: 300, y: 300), move: 0)
        let swipe = Touch(kind: .swipe, start: 1, from: VideoPoint(x: 300, y: 600), to: VideoPoint(x: 300, y: 200), move: 0.4)
        let preset = try ringPreset(name: "Filled Burst")

        func lenses(effect: Effect, touch: Touch, at time: Double) -> [DistortionBatch] {
            var frame = TouchFrame()
            TouchComposer(style: preset.tuned(effect: effect, on: true)).draw(touch: touch, at: time, into: &frame)
            return frame.distortions
        }

        // Taps: each bends just after landing; Smear is for swipes only.
        for effect in [Effect.ripple, .glass, .dent, .shockwave, .glitch] {
            #expect(lenses(effect: effect, touch: tap, at: 1.1).count == 1, "\(effect)")
        }

        #expect(lenses(effect: .smear, touch: tap, at: 1.1).isEmpty)
        #expect(lenses(effect: .smear, touch: swipe, at: 1.2).count == 1)

        // Distortions are one at a time; lighting effects stack.
        let rippled = preset.tuned(effect: .ripple, on: true).turning(effect: .neon, on: true)
        let glassed = rippled.turning(effect: .glass, on: true)
        #expect(glassed.distortion == .glass)
        #expect(!glassed.isOn(effect: .ripple))
        #expect(glassed.isOn(effect: .neon))

        // A dent springs back past flat (a bulge) after the finger lifts.
        var springingFrame = TouchFrame()
        TouchComposer(style: preset.tuned(effect: .dent, on: true)).draw(touch: tap, at: 1 + 0.2 + 0.125, into: &springingFrame)
        let springing = try #require(springingFrame.draws(of: .dent, as: DentDraw.self).first)
        #expect(springing.depth < 0)
    }

    @Test func colorOpacityFadesWhatTheTouchDrawsButNotDistortions() throws {
        #expect(RGBColor(hex: "#FF000080")?.alpha == 128.0 / 255)
        #expect(RGBColor(hex: "#FF0000")?.hex == "#FF0000")
        #expect(RGBColor(red: 1, green: 0, blue: 0, alpha: 0.5).hex == "#FF000080")

        let tap = Touch(kind: .tap, start: 1, from: VideoPoint(x: 300, y: 300), to: VideoPoint(x: 300, y: 300), move: 0)
        var style = try ringPreset(name: "Filled Burst").tuned(effect: .glitch, on: true)
        let opaque = TouchComposer(style: style)
        style.color = "#FFFFFF00"
        let clear = TouchComposer(style: style)
        var opaqueFrame = TouchFrame()
        var clearFrame = TouchFrame()
        opaque.draw(touch: tap, at: 1.1, into: &opaqueFrame)
        clear.draw(touch: tap, at: 1.1, into: &clearFrame)

        #expect(opaqueFrame.shapes.contains { shape in
            return shape.stroke.w > 0
        })
        #expect(clearFrame.shapes.allSatisfy { shape in
            return shape.stroke.w == 0 && shape.fill.w == 0
        })
        #expect(clearFrame.distortions == opaqueFrame.distortions)
    }

    @Test func cometShedsTheSameSparklesEveryTime() {
        let swipe = Touch(kind: .swipe, start: 2, from: VideoPoint(x: 100, y: 400), to: VideoPoint(x: 100, y: 100), move: 0.4)
        var style = TouchStyle()
        style.trail.kind = .comet
        style.trail.sparkle = 1
        let composer = TouchComposer(style: style)
        let first = Self.shapes(touch: swipe, at: 2.3, composer: composer)

        #expect(first.count > 30)
        #expect(first == Self.shapes(touch: swipe, at: 2.3, composer: composer))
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

/// One of Ring's presets.
private func ringPreset(name: String) throws -> any StylePreset {
    return try #require(TouchStyle.presets(kind: .ring).first { preset in
        return preset.name == name
    })
}
