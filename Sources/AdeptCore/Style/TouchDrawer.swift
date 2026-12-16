//
//  TouchDrawer.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// Turns touches into shapes for one moment of the video, using a `TouchStyle`.
///
/// Every indicator shares the same life: it appears (pop or spring), stays while the finger is
/// down (a tap's `hold`, a swipe's travel), then fades and swells. Each indicator draws that
/// life its own way.
public struct TouchDrawer: Sendable {
    public var style: TouchStyle

    public init(style: TouchStyle = TouchStyle()) {
        self.style = style
    }

    /// When the touch has finished drawing, in video seconds.
    public func endTime(of touch: Touch) -> Double {
        let look = self.style
        let lift = liftTime(of: touch, look: look)
        var end = lift + look.timing.fadeOut

        if touch.kind != .swipe && look.ripple.enabled {
            end = max(end, look.ripple.delay + look.ripple.length)
        }

        switch look.indicator {
        case .sonar:
            let settings = look.settings
            end = max(end, Double(max(settings.sonarRings, 1) - 1) * settings.sonarInterval + settings.sonarLength)

        case .ringBurst:

            // The burst happens when the finger lifts (immediately, for a tap).
            end = self.burstDelay(of: touch) + look.settings.burstLength

        default:
            break
        }

        return touch.start + end
    }

    /// Appends the shapes for one touch at a moment in the video, back to front.
    ///
    /// - Parameter color: a color sampled from the footage, used in place of the look's own color.
    public func draw(touch: Touch, color: RGBColor? = nil, at now: Double, into shapes: inout [ShapeDraw]) {
        let age = now - touch.start

        if age < 0 || now > endTime(of: touch) {
            return
        }

        let look = self.style
        let paint = color ?? look.rgbColor
        let lift = liftTime(of: touch, look: look)

        // After the finger lifts, the indicator fades and swells a little.
        let fading = Self.clamp(value: (age - lift) / look.timing.fadeOut)
        let opacity = 1 - fading
        let scale = appearScale(age: age, timing: look.timing) * (1 + look.timing.swell * fading)
        let here = position(of: touch, at: now)

        if touch.kind == .swipe {
            drawTrail(touch: touch, look: look, paint: paint, scale: scale, opacity: opacity, now: now, into: &shapes)
        }

        if touch.kind != .swipe && look.ripple.enabled {
            drawRipple(at: here, age: age, look: look, paint: paint, into: &shapes)
        }

        if look.glowOpacity > 0 && look.indicator != .ringBurst {
            let radius = look.size * look.glowSize * scale / 2
            shapes.append(ShapeDraw(center: Self.simdPoint(from: here), outerRadius: Float(radius), strokeWidth: 0,
                                    fill: paint.premultiplied(opacity: look.glowOpacity * opacity), stroke: .zero, softness: Float(radius)))
        }

        switch look.indicator {
        case .ring:
            drawCircle(at: here, look: look, paint: paint, scale: scale, opacity: opacity, filled: true, into: &shapes)

        case .halo:
            drawHalo(at: here, look: look, paint: paint, scale: scale, opacity: opacity, into: &shapes)

        case .sonar:
            drawSonar(touch: touch, age: age, look: look, paint: paint, into: &shapes)

        case .ringBurst:
            drawRingBurst(touch: touch, age: age, look: look, paint: paint, into: &shapes)
        }
    }

    /// Where the finger is: swipes move in a straight line at an even pace.
    public func position(of touch: Touch, at now: Double) -> VideoPoint {
        if let path = touch.path, !path.isEmpty {
            return Self.position(on: path, at: now - touch.start)
        }

        let travel = travelTime(of: touch)

        if travel <= 0 {
            return touch.to
        }

        let progress = Self.clamp(value: (now - touch.start) / travel)
        return VideoPoint(x: touch.from.x + (touch.to.x - touch.from.x) * progress,
                          y: touch.from.y + (touch.to.y - touch.from.y) * progress)
    }

    // MARK: - Indicators
    private func drawCircle(at point: VideoPoint, look: TouchStyle, paint: RGBColor, scale: Double, opacity: Double, filled: Bool, into shapes: inout [ShapeDraw]) {
        if opacity <= 0.01 {
            return
        }

        let size = look.size * scale
        let fill = filled ? paint.premultiplied(opacity: look.fillOpacity * opacity) : SIMD4<Float>.zero
        shapes.append(ShapeDraw(center: Self.simdPoint(from: point), outerRadius: Float(size / 2), strokeWidth: Float(size * look.outlineWidth),
                                fill: fill, stroke: paint.premultiplied(opacity: look.outlineOpacity * opacity)))
    }

    // A band of light with no hard edge anywhere: it fades smoothly outward and inward, around a
    // faint glow at the center.
    private func drawHalo(at point: VideoPoint, look: TouchStyle, paint: RGBColor, scale: Double, opacity: Double, into shapes: inout [ShapeDraw]) {
        if opacity <= 0.01 {
            return
        }

        let size = look.size * scale
        let spread = size * look.settings.haloSoftness
        var band = ShapeDraw(center: Self.simdPoint(from: point), outerRadius: Float(size / 2 + spread), strokeWidth: Float(size * look.settings.haloWidth + spread * 2),
                             fill: paint.premultiplied(opacity: look.fillOpacity * opacity), stroke: paint.premultiplied(opacity: look.outlineOpacity * opacity),
                             softness: Float(max(spread, 1)))
        band.innerSoftness = Float(max(spread, 1))
        shapes.append(band)
    }

    // Rings sent out one after another from where the finger was when each was sent.
    private func drawSonar(touch: Touch, age: Double, look: TouchStyle, paint: RGBColor, into shapes: inout [ShapeDraw]) {
        let settings = look.settings

        for ring in 0..<max(settings.sonarRings, 1) {
            let sent = Double(ring) * settings.sonarInterval
            let progress = (age - sent) / settings.sonarLength

            if progress < 0 || progress > 1 {
                continue
            }

            let size = look.size * (0.3 + (settings.sonarGrowth - 0.3) * Self.easeOut(value: progress))
            let center = position(of: touch, at: touch.start + sent)
            shapes.append(ShapeDraw(center: Self.simdPoint(from: center), outerRadius: Float(size / 2), strokeWidth: Float(look.size * look.outlineWidth),
                                    fill: .zero, stroke: paint.premultiplied(opacity: look.outlineOpacity * (1 - progress))))
        }
    }

    // A dot whose hole opens faster than its edge grows, so it bursts into a ring that thins to a
    // hairline. On a swipe, the dot follows the finger and bursts where it lifts.
    private func drawRingBurst(touch: Touch, age: Double, look: TouchStyle, paint: RGBColor, into shapes: inout [ShapeDraw]) {
        let settings = look.settings
        let travel = self.burstDelay(of: touch)

        if age < travel {
            let radius = look.size * settings.burstStart / 2
            shapes.append(ShapeDraw(center: Self.simdPoint(from: position(of: touch, at: touch.start + age)), outerRadius: Float(radius), strokeWidth: 0,
                                    fill: paint.premultiplied(opacity: look.outlineOpacity), stroke: .zero))
            return
        }

        let progress = Self.clamp(value: (age - travel) / settings.burstLength)
        let outer = look.size * (settings.burstStart + (settings.burstEnd - settings.burstStart) * Self.easeOut(value: progress)) / 2
        let hole = 1 - pow(1 - progress, settings.burstHoleSpeed)
        let stroke = outer * (1 - hole)
        let opacity = progress < 0.5 ? 1 : 1 - (progress - 0.5) / 0.5

        if stroke < 0.25 || opacity <= 0.01 {
            return
        }

        shapes.append(ShapeDraw(center: Self.simdPoint(from: touch.to), outerRadius: Float(outer), strokeWidth: Float(stroke),
                                fill: .zero, stroke: paint.premultiplied(opacity: look.outlineOpacity * opacity)))
    }

    private func drawRipple(at point: VideoPoint, age: Double, look: TouchStyle, paint: RGBColor, into shapes: inout [ShapeDraw]) {
        let ripple = look.ripple
        let progress = (age - ripple.delay) / ripple.length

        if progress < 0 || progress > 1 {
            return
        }

        let opacity = ripple.opacity * (1 - progress)

        if opacity <= 0.01 {
            return
        }

        let size = look.size * (1 + (ripple.growth - 1) * Self.easeOut(value: progress))
        shapes.append(ShapeDraw(center: Self.simdPoint(from: point), outerRadius: Float(size / 2), strokeWidth: Float(size * ripple.width),
                                fill: .zero, stroke: paint.premultiplied(opacity: opacity)))
    }

    // MARK: - Trails
    private func drawTrail(touch: Touch, look: TouchStyle, paint: RGBColor, scale: Double, opacity: Double, now: Double, into shapes: inout [ShapeDraw]) {
        let trail = look.trail
        let tailTime = max(now - trail.length, touch.start)

        if tailTime >= now || opacity <= 0.01 {
            return
        }

        switch trail.kind {
        case .none:
            return

        case .ghosts:

            // Fading, shrinking copies of the indicator's circle where the finger just was.
            let copies = max(trail.count, 1)

            for step in 1...copies {
                let then = now - trail.length * Double(step) / Double(copies)

                if then < touch.start {
                    break
                }

                let share = 1 - Double(step) / Double(copies + 1)
                let ghostScale = scale * (0.55 + 0.45 * share)
                drawCircle(at: position(of: touch, at: then), look: look, paint: paint, scale: ghostScale, opacity: opacity * trail.opacity * share,
                           filled: true, into: &shapes)
            }

        case .line:
            let headRadius = look.size * scale * trail.width / 2
            let color = paint.premultiplied(opacity: trail.opacity * opacity)

            // A straight swipe is one tapered line. A drawn path is many short ones, so the trail
            // bends with it; each piece narrows and fades by how far back along the trail it is.
            let pieces = touch.path == nil ? 1 : 24

            for piece in 0..<pieces {
                let tailEnd = tailTime + (now - tailTime) * Double(piece) / Double(pieces)
                let headEnd = tailTime + (now - tailTime) * Double(piece + 1) / Double(pieces)
                let tailShare = (now - tailEnd) / trail.length
                let headShare = (now - headEnd) / trail.length
                shapes.append(ShapeDraw(lineFrom: Self.simdPoint(from: self.position(of: touch, at: tailEnd)),
                                        to: Self.simdPoint(from: self.position(of: touch, at: headEnd)),
                                        headRadius: Float(headRadius * (1 - trail.taper * headShare)),
                                        tailRadius: Float(headRadius * (1 - trail.taper * tailShare)),
                                        color: color * Float(1 - headShare), tailOpacity: Float((1 - tailShare) / max(1 - headShare, 0.001))))
            }

        case .dots:
            let count = max(trail.count, 1)

            for step in 1...count {
                let then = now - trail.length * Double(step) / Double(count)

                if then < touch.start {
                    break
                }

                let share = 1 - Double(step) / Double(count + 1)
                let radius = look.size * scale * trail.width / 2 * (1 - trail.taper * (1 - share))
                shapes.append(ShapeDraw(center: Self.simdPoint(from: position(of: touch, at: then)), outerRadius: Float(radius), strokeWidth: 0,
                                        fill: paint.premultiplied(opacity: trail.opacity * opacity * share), stroke: .zero))
            }
        }
    }

    // MARK: - Timing
    private func travelTime(of touch: Touch) -> Double {
        if touch.kind != .swipe {
            return 0
        }

        // A drawn path takes exactly as long as it was drawn.
        if touch.path != nil {
            return touch.move
        }

        return max(touch.move, self.style.minimumSwipe)
    }

    /// Where a drawn path is a number of seconds in, interpolating between its points.
    static func position(on path: [PathPoint], at time: Double) -> VideoPoint {
        var previous = path[0]

        if time <= previous.time {
            return previous.point
        }

        for next in path.dropFirst() {
            if time <= next.time {
                let span = max(next.time - previous.time, 0.000_001)
                let share = (time - previous.time) / span
                return VideoPoint(x: previous.point.x + (next.point.x - previous.point.x) * share,
                                  y: previous.point.y + (next.point.y - previous.point.y) * share)
            }

            previous = next
        }

        return previous.point
    }

    private func liftTime(of touch: Touch, look: TouchStyle) -> Double {
        switch touch.kind {
        case .tap:
            return look.timing.hold

        case .longPress:
            return touch.move

        case .swipe:
            return self.travelTime(of: touch)
        }
    }

    /// How long a Ring Burst waits as a dot before bursting: until the finger lifts.
    private func burstDelay(of touch: Touch) -> Double {
        switch touch.kind {
        case .tap:
            return 0

        case .longPress:
            return touch.move

        case .swipe:
            return self.travelTime(of: touch)
        }
    }

    /// Size while appearing: eases in from `startScale`, or springs past full size and settles.
    func appearScale(age: Double, timing: Timing) -> Double {
        let start = timing.startScale

        if !timing.spring {
            return start + (1 - start) * Self.easeOut(value: age / timing.popIn)
        }

        // A damped spring that crosses full size at half the pop-in time and overshoots by
        // `springBounce` of the starting gap.
        let bounce = min(max(timing.springBounce, 0.01), 0.95)
        let damping = -log(bounce) / timing.popIn
        let frequency = Double.pi / timing.popIn
        return 1 - (1 - start) * exp(-damping * age) * cos(frequency * age)
    }

    static func easeOut(value: Double) -> Double {
        let clamped = clamp(value: value)
        return 1 - pow(1 - clamped, 3)
    }

    static func clamp(value: Double) -> Double {
        return min(max(value, 0), 1)
    }

    static func simdPoint(from point: VideoPoint) -> SIMD2<Float> {
        return SIMD2<Float>(Float(point.x), Float(point.y))
    }
}

/// Every touch in a recording, with its sampled color if color sampling is on.
public struct TouchOverlay: Sendable {
    public var touches: [Touch]

    /// One entry per touch: a color sampled from the footage, or nil to use the style's color.
    public var colors: [RGBColor?]

    public var drawer: TouchDrawer

    public init(touches: [Touch], style: TouchStyle = TouchStyle(), colors: [RGBColor?] = []) {
        self.touches = touches
        self.drawer = TouchDrawer(style: style)
        self.colors = colors
    }

    /// The shapes for one moment in the video, in drawing order. Empty when nothing is on screen.
    public func shapes(at now: Double) -> [ShapeDraw] {
        var shapes: [ShapeDraw] = []

        for (index, touch) in touches.enumerated() {
            let color = index < colors.count ? colors[index] : nil
            drawer.draw(touch: touch, color: color, at: now, into: &shapes)
        }

        return shapes
    }
}
