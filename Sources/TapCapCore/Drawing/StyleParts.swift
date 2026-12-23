//
//  StyleParts.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// The parts every style but Fire shares: the trail a swipe leaves, the pulse under a tap, the
/// soft glow, and the filled circle with an outline (Ring's indicator, and the trail's ghosts).
enum StyleParts {

    /// A filled circle with an outline, lit if an effect lights outlines.
    static func drawCircle(moment: TouchMoment, at point: VideoPoint, scale: Double, opacity: Double, into shapes: inout [ShapeDraw]) {
        if opacity <= 0.01 {
            return
        }

        let style = moment.style
        let size = style.touchSize * scale
        let paint = moment.paint
        shapes.append(moment.lit(outline: ShapeDraw(center: Motion.simdPoint(from: point), outerRadius: Float(size / 2),
                                                    strokeWidth: Float(size * style.outlineWidth),
                                                    fill: paint.premultiplied(opacity: style.fillOpacity * opacity),
                                                    stroke: paint.premultiplied(opacity: style.outlineOpacity * opacity))))
    }

    /// A soft glow behind the indicator, which keeps it visible on light screens.
    static func drawGlow(moment: TouchMoment, into shapes: inout [ShapeDraw]) {
        let style = moment.style

        if style.glowOpacity <= 0 {
            return
        }

        let radius = style.touchSize * style.glowSize * moment.scale / 2
        shapes.append(ShapeDraw(center: Motion.simdPoint(from: moment.here), outerRadius: Float(radius), strokeWidth: 0,
                                fill: moment.paint.premultiplied(opacity: style.glowOpacity * moment.opacity), stroke: .zero,
                                softness: Float(radius)))
    }

    /// A ring that spreads out from a tap or long press.
    static func drawPulse(moment: TouchMoment, into shapes: inout [ShapeDraw]) {
        let style = moment.style
        let pulse = style.pulse
        let progress = (moment.age - pulse.delay) / pulse.length

        if progress < 0 || progress > 1 {
            return
        }

        let opacity = pulse.opacity * (1 - progress)

        if opacity <= 0.01 {
            return
        }

        let size = style.touchSize * (1 + (pulse.growth - 1) * Motion.easeOut(value: progress))
        shapes.append(moment.lit(outline: ShapeDraw(center: Motion.simdPoint(from: moment.here), outerRadius: Float(size / 2),
                                                    strokeWidth: Float(size * pulse.width), fill: .zero,
                                                    stroke: moment.paint.premultiplied(opacity: opacity))))
    }

    // MARK: - Trails
    /// What a moving finger leaves behind, in the style's trail kind.
    static func drawTrail(moment: TouchMoment, into shapes: inout [ShapeDraw]) {
        let trail = moment.style.trail
        let now = moment.now
        let tailTime = max(now - trail.length, moment.touch.start)

        if tailTime >= now || moment.opacity <= 0.01 {
            return
        }

        switch trail.kind {
        case .none:
            return

        case .ghosts:
            self.drawGhosts(moment: moment, into: &shapes)

        case .line:
            self.drawLine(moment: moment, tailTime: tailTime, into: &shapes)

        case .dots:
            self.drawDots(moment: moment, into: &shapes)

        case .comet:
            self.drawComet(moment: moment, tailTime: tailTime, into: &shapes)
        }
    }

    // Fading, shrinking copies of the circle where the finger just was.
    private static func drawGhosts(moment: TouchMoment, into shapes: inout [ShapeDraw]) {
        let trail = moment.style.trail
        let copies = max(trail.count, 1)

        for step in 1...copies {
            let then = moment.now - trail.length * Double(step) / Double(copies)

            if then < moment.touch.start {
                break
            }

            let share = 1 - Double(step) / Double(copies + 1)
            self.drawCircle(moment: moment, at: moment.composer.position(of: moment.touch, at: then), scale: moment.scale * (0.55 + 0.45 * share),
                            opacity: moment.opacity * trail.opacity * share, into: &shapes)
        }
    }

    // A tapered line. A straight swipe is one line; a drawn path is many short ones, so the trail
    // bends with it, each piece narrowing and fading by how far back along the trail it is.
    private static func drawLine(moment: TouchMoment, tailTime: Double, into shapes: inout [ShapeDraw]) {
        let trail = moment.style.trail
        let headRadius = moment.style.touchSize * moment.scale * trail.width / 2
        let color = moment.paint.premultiplied(opacity: trail.opacity * moment.opacity)
        let pieces = moment.touch.path == nil ? 1 : 24

        for piece in 0..<pieces {
            var line = self.trailPiece(moment: moment, tailTime: tailTime, piece: piece, of: pieces, headRadius: headRadius, color: color)
            line = moment.lit(outline: line)
            shapes.append(line)
        }
    }

    // Dots where the finger just was, smaller and fainter further back.
    private static func drawDots(moment: TouchMoment, into shapes: inout [ShapeDraw]) {
        let trail = moment.style.trail
        let count = max(trail.count, 1)

        for step in 1...count {
            let then = moment.now - trail.length * Double(step) / Double(count)

            if then < moment.touch.start {
                break
            }

            let share = 1 - Double(step) / Double(count + 1)
            let radius = moment.style.touchSize * moment.scale * trail.width / 2 * (1 - trail.taper * (1 - share))
            shapes.append(ShapeDraw(center: Motion.simdPoint(from: moment.composer.position(of: moment.touch, at: then)), outerRadius: Float(radius),
                                    strokeWidth: 0, fill: moment.paint.premultiplied(opacity: trail.opacity * moment.opacity * share), stroke: .zero))
        }
    }

    // A glowing streak, white-hot near the finger and tapering behind it, shedding sparkles that
    // drift off it, twinkle, and fade.
    private static func drawComet(moment: TouchMoment, tailTime: Double, into shapes: inout [ShapeDraw]) {
        let trail = moment.style.trail
        let touch = moment.touch
        let now = moment.now
        let headRadius = moment.style.touchSize * moment.scale * trail.width / 2
        let color = moment.paint.premultiplied(opacity: trail.opacity * moment.opacity)
        let pieces = 24

        for piece in 0..<pieces {
            var line = self.trailPiece(moment: moment, tailTime: tailTime, piece: piece, of: pieces, headRadius: headRadius, color: color)
            let headShare = (now - (tailTime + (now - tailTime) * Double(piece + 1) / Double(pieces))) / trail.length
            line.core = Float(0.9 * (1 - headShare))
            line.bloom = Float(headRadius * 3)
            line.bloomOpacity = 0.8
            shapes.append(line)
        }

        if trail.sparkle <= 0 {
            return
        }

        // Sparkles are shed from fixed moments along the swipe, so each one keeps its place from
        // frame to frame. Each lives up to twice the trail's length.
        let spacing = 1.0 / 90
        let longest = trail.length * 2
        let travelEnd = touch.start + moment.composer.travelTime(of: touch)
        let first = max(0, Int(((now - longest) - touch.start) / spacing))
        let last = Int((min(now, travelEnd) - touch.start) / spacing)

        if last < first {
            return
        }

        for slot in first...last {
            let shed = touch.start + Double(slot) * spacing

            if Motion.random(seed: touch.start, index: slot, salt: 10) > trail.sparkle {
                continue
            }

            let life = longest * (0.5 + 0.5 * Motion.random(seed: touch.start, index: slot, salt: 11))
            let progress = (now - shed) / life

            if progress < 0 || progress >= 1 {
                continue
            }

            let angle = 2 * Double.pi * Motion.random(seed: touch.start, index: slot, salt: 12)
            let drift = headRadius * (0.6 + 2.4 * Motion.random(seed: touch.start, index: slot, salt: 13)) * (0.4 + progress)
            let origin = moment.composer.position(of: touch, at: shed)
            let point = SIMD2<Float>(Float(origin.x + cos(angle) * drift), Float(origin.y + sin(angle) * drift))
            let twinkle = 0.6 + 0.4 * sin((now - shed) * 40 + 6.28 * Motion.random(seed: touch.start, index: slot, salt: 14))
            let radius = headRadius * 0.3 * (0.5 + Motion.random(seed: touch.start, index: slot, salt: 15)) * (1 - progress)
            var sparkle = ShapeDraw(center: point, outerRadius: Float(max(radius, 0.6)), strokeWidth: 0,
                                    fill: moment.paint.premultiplied(opacity: trail.opacity * moment.opacity * (1 - progress) * twinkle), stroke: .zero)
            sparkle.fill = SIMD4<Float>(sparkle.fill.w, sparkle.fill.w, sparkle.fill.w, sparkle.fill.w) * 0.5 + sparkle.fill * 0.5
            sparkle.core = 1
            sparkle.bloom = Float(radius * 4)
            sparkle.bloomOpacity = 0.6
            shapes.append(sparkle)
        }
    }

    // One piece of a tapered line trail: from `piece` to `piece + 1` of `pieces` along the trail,
    // narrowing and fading by how far back it is.
    private static func trailPiece(moment: TouchMoment, tailTime: Double, piece: Int, of pieces: Int, headRadius: Double,
                                   color: SIMD4<Float>) -> ShapeDraw {
        let trail = moment.style.trail
        let now = moment.now
        let tailEnd = tailTime + (now - tailTime) * Double(piece) / Double(pieces)
        let headEnd = tailTime + (now - tailTime) * Double(piece + 1) / Double(pieces)
        let tailShare = (now - tailEnd) / trail.length
        let headShare = (now - headEnd) / trail.length
        return ShapeDraw(lineFrom: Motion.simdPoint(from: moment.composer.position(of: moment.touch, at: tailEnd)),
                         to: Motion.simdPoint(from: moment.composer.position(of: moment.touch, at: headEnd)),
                         headRadius: Float(headRadius * (1 - trail.taper * headShare)),
                         tailRadius: Float(headRadius * (1 - trail.taper * tailShare)),
                         color: color * Float(1 - headShare), tailOpacity: Float((1 - tailShare) / max(1 - headShare, 0.001)))
    }
}
