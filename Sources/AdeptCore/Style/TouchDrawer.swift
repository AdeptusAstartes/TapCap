//
//  TouchDrawer.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation
import simd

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

        if touch.kind != .swipe && look.pulse.enabled {
            end = max(end, look.pulse.delay + look.pulse.length)
        }

        switch look.indicator {
        case .sonar:
            let settings = look.settings
            end = max(end, Double(max(settings.sonarRings, 1) - 1) * settings.sonarInterval + settings.sonarLength)

        case .ringBurst:

            // The burst happens when the finger lifts (immediately, for a tap).
            end = self.burstDelay(of: touch) + look.settings.burstLength

        case .fire:
            end = self.fireBurnStart(lift: lift) + look.settings.fireBurnout

        default:
            break
        }

        if let sparksStart = self.sparksStart(of: touch) {
            end = max(end, sparksStart + look.sparks.life)
        }

        if self.streamsSparks(touch: touch) {
            end = max(end, self.travelTime(of: touch) + look.sparks.life)
        }

        if let glintStart = self.glintStart(of: touch) {
            end = max(end, glintStart + look.glint.life)
        }

        if self.charges(touch: touch) {
            end = max(end, lift + look.charge.flashLength)
        }

        for (effect, length) in [(Effect.ripple, look.ripple.length), (.shockwave, look.shockwave.length), (.glitch, look.glitch.length)] {
            if let start = self.impactStart(of: touch, effect: effect) {
                end = max(end, start + length)
            }
        }

        if look.isOn(effect: .dent) {
            end = max(end, lift + Self.dentSettle)
        }

        if look.isOn(effect: .smear) && touch.kind == .swipe {
            end = max(end, self.travelTime(of: touch) + look.smear.settle)
        }

        return touch.start + end
    }

    /// Appends what to draw for one touch at a moment in the video, back to front.
    public func draw(touch: Touch, at now: Double, into frame: inout TouchFrame) {
        let age = now - touch.start

        if age < 0 || now > endTime(of: touch) {
            return
        }

        if self.style.indicator == .fire {
            self.drawFire(touch: touch, now: now, age: age, into: &frame)
            return
        }

        self.drawShapes(touch: touch, now: now, age: age, into: &frame.shapes)
        self.drawLenses(touch: touch, now: now, age: age, into: &frame.lenses)
    }

    // MARK: - Distortion effects

    /// Seconds a dent takes to press in, and to spring back after the finger lifts.
    static let dentPress = 0.12
    static let dentSettle = 0.6

    /// Seconds into the touch when an effect that happens once (Ripple, Shockwave, Glitch)
    /// starts, or nil if it's off: as the finger lands on a tap or long press, as it lifts from
    /// a swipe (which moves the moment it lands), and as a Ring Burst bursts.
    private func impactStart(of touch: Touch, effect: Effect) -> Double? {
        let look = self.style

        if !look.isOn(effect: effect) {
            return nil
        }

        if look.indicator == .ringBurst {
            return self.burstDelay(of: touch)
        }

        return touch.kind == .swipe ? self.travelTime(of: touch) : 0
    }

    // The lenses for one touch: the ones that happen once (a ripple, a shockwave, a glitch), a
    // dent and a glass lens under the finger, and a smear along a swipe.
    private func drawLenses(touch: Touch, now: Double, age: Double, into lenses: inout [LensDraw]) {
        let look = self.style
        self.drawShockwave(touch: touch, age: age, into: &lenses)
        self.drawGlitch(touch: touch, age: age, into: &lenses)
        self.drawDent(touch: touch, now: now, age: age, into: &lenses)
        self.drawSmear(touch: touch, age: age, into: &lenses)

        if let start = self.impactStart(of: touch, effect: .ripple) {
            let ripple = look.ripple
            let progress = (age - start) / max(ripple.length, 0.05)

            if progress > 0 && progress < 1 {
                let origin = self.position(of: touch, at: touch.start + start)
                let wavelength = look.touchSize * ripple.wavelength
                let front = look.touchSize * (0.3 + ripple.reach * progress)
                var lens = LensDraw(center: Self.simdPoint(from: origin), radius: Float(front + wavelength * 5),
                                    kind: .ripple, opacity: Float(pow(1 - progress, 1.5)))
                lens.first = Float(front)
                lens.second = Float(wavelength)
                lens.third = Float(look.touchSize * ripple.strength)
                lens.fourth = Float(ripple.highlight)
                lenses.append(lens)
            }
        }

        if !look.isOn(effect: .glass) {
            return
        }

        // The indicator's own appearance: grows in, then fades after the finger lifts.
        let lift = self.liftTime(of: touch, look: look)
        let fading = Self.clamp(value: (age - lift) / look.timing.fadeOut)
        let appear = Self.clamp(value: age / max(look.timing.popIn, 0.01))
        let opacity = Float((1 - fading) * appear)
        let scale = self.appearScale(age: age, timing: look.timing)
        let center = Self.simdPoint(from: self.position(of: touch, at: now))

        if opacity <= 0.005 {
            return
        }

        let radius = look.touchSize * look.glass.size * scale / 2
        var lens = LensDraw(center: center, radius: Float(radius), kind: .glass, opacity: opacity)
        lens.first = Float(1 + (look.glass.magnify - 1) * Double(opacity))
        lens.second = Float(radius * look.glass.refraction * 2)
        lens.third = Float(look.glass.fringe)
        lens.fourth = Float(look.glass.highlight)
        lenses.append(lens)
    }

    private func drawShapes(touch: Touch, now: Double, age: Double, into shapes: inout [ShapeDraw]) {
        let look = self.style
        let first = shapes.count

        // Prism shapes are painted pure red, the hue the shader turns through the rainbow.
        let paint = look.isOn(effect: .prism) ? RGBColor(red: 1, green: 0, blue: 0) : look.rgbColor
        let lift = liftTime(of: touch, look: look)

        // After the finger lifts, the indicator fades and swells a little.
        let fading = Self.clamp(value: (age - lift) / look.timing.fadeOut)
        let opacity = (1 - fading) * self.flicker(age: age)
        let scale = appearScale(age: age, timing: look.timing) * (1 + look.timing.swell * fading)
        let here = position(of: touch, at: now)

        if touch.kind == .swipe {
            drawTrail(touch: touch, look: look, paint: paint, scale: scale, opacity: opacity, now: now, into: &shapes)
        }

        if touch.kind != .swipe && look.pulse.enabled {
            drawPulse(at: here, age: age, look: look, paint: paint, into: &shapes)
        }

        // Neon's bloom takes the place of the soft glow.
        if look.glowOpacity > 0 && look.indicator != .ringBurst && !look.isOn(effect: .neon) {
            let radius = look.touchSize * look.glowSize * scale / 2
            shapes.append(ShapeDraw(center: Self.simdPoint(from: here), outerRadius: Float(radius), strokeWidth: 0,
                                    fill: paint.premultiplied(opacity: look.glowOpacity * opacity), stroke: .zero, softness: Float(radius)))
        }

        if self.charges(touch: touch) && age < lift {
            self.drawCharging(touch: touch, at: here, age: age, lift: lift, paint: paint, into: &shapes)
        }

        switch look.indicator {
        case .ring:
            drawCircle(at: here, look: look, paint: paint, scale: scale, opacity: opacity, filled: true, into: &shapes)

        case .halo:
            drawHalo(at: here, now: now, look: look, paint: paint, scale: scale, opacity: opacity, into: &shapes)

        case .sonar:
            drawSonar(touch: touch, age: age, look: look, paint: paint, into: &shapes)

        case .ringBurst:
            drawRingBurst(touch: touch, age: age, look: look, paint: paint, into: &shapes)

        case .fire:
            break
        }

        if let sparksStart = self.sparksStart(of: touch) {
            self.drawSparks(touch: touch, age: age, start: sparksStart, paint: paint, into: &shapes)
        }

        if self.streamsSparks(touch: touch) {
            self.drawSparkStream(touch: touch, age: age, paint: paint, into: &shapes)
        }

        if self.charges(touch: touch) && age >= lift {
            self.drawFlash(touch: touch, at: here, age: age, lift: lift, paint: paint, into: &shapes)
        }

        if let glintStart = self.glintStart(of: touch) {
            self.drawGlint(touch: touch, age: age, start: glintStart, scale: scale, paint: paint, into: &shapes)
        }

        // Everything that moves on its own needs the time; the color's opacity, Prism and Plasma
        // apply to every shape of the touch.
        let prism = look.isOn(effect: .prism) ? look.prism : nil
        let plasma = look.isOn(effect: .plasma) ? look.plasma : nil
        let alpha = Float(look.rgbColor.alpha)

        for index in first..<shapes.count {
            shapes[index].time = Float(now)

            if alpha < 1 {
                shapes[index].fill *= alpha
                shapes[index].stroke *= alpha
            }

            if let prism {
                shapes[index].prism = Float(prism.amount)
                shapes[index].prismSpeed = Float(prism.speed)
                shapes[index].prismBands = Float(prism.bands)
            }

            if let plasma {
                shapes[index].plasma = Float(plasma.turbulence)
                shapes[index].plasmaSpeed = Float(plasma.speed)
            }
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

        let size = look.touchSize * scale
        let fill = filled ? paint.premultiplied(opacity: look.fillOpacity * opacity) : SIMD4<Float>.zero
        shapes.append(self.lit(shape: ShapeDraw(center: Self.simdPoint(from: point), outerRadius: Float(size / 2), strokeWidth: Float(size * look.outlineWidth),
                                                fill: fill, stroke: paint.premultiplied(opacity: look.outlineOpacity * opacity))))
    }

    // A band of light with no hard edge anywhere: it fades smoothly outward and inward, around a
    // faint glow at the center.
    private func drawHalo(at point: VideoPoint, now: Double, look: TouchStyle, paint: RGBColor, scale: Double, opacity: Double, into shapes: inout [ShapeDraw]) {
        if opacity <= 0.01 {
            return
        }

        let size = look.touchSize * scale
        let spread = size * look.settings.haloSoftness

        if look.isOn(effect: .radiant) {
            let radiant = look.radiant
            var light = ShapeDraw(center: Self.simdPoint(from: point), outerRadius: Float(size * radiant.reach), strokeWidth: 0,
                                  fill: paint.premultiplied(opacity: radiant.opacity * opacity), stroke: .zero)
            light.radiant = Float(max(radiant.core, 0.001))
            light.falloff = Float(radiant.falloff)
            light.shimmer = Float(radiant.shimmer)
            light.time = Float(now)
            shapes.append(light)
        }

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

            let size = look.touchSize * (0.3 + (settings.sonarGrowth - 0.3) * Self.easeOut(value: progress))
            let center = Self.simdPoint(from: position(of: touch, at: touch.start + sent))
            let opacity = look.outlineOpacity * (1 - progress) * self.flicker(age: age - sent)

            // Neon's wake: light fading inward behind the ring, longer as it speeds out.
            if look.isOn(effect: .neon) && look.neon.wake > 0 {
                let wake = look.touchSize * look.neon.wake
                var trail = ShapeDraw(center: center, outerRadius: Float(size / 2), strokeWidth: Float(wake),
                                      fill: .zero, stroke: paint.premultiplied(opacity: opacity * 0.45))
                trail.innerSoftness = Float(wake)
                shapes.append(trail)
            }

            shapes.append(self.lit(shape: ShapeDraw(center: center, outerRadius: Float(size / 2), strokeWidth: Float(look.touchSize * look.outlineWidth),
                                                    fill: .zero, stroke: paint.premultiplied(opacity: opacity))))
        }
    }

    // A dot whose hole opens faster than its edge grows, so it bursts into a ring that thins to a
    // hairline. On a swipe, the dot follows the finger and bursts where it lifts.
    private func drawRingBurst(touch: Touch, age: Double, look: TouchStyle, paint: RGBColor, into shapes: inout [ShapeDraw]) {
        let settings = look.settings
        let travel = self.burstDelay(of: touch)

        if age < travel {
            // The dot is a ring whose outline fills it, so it bursts open without a jump.
            let radius = look.touchSize * settings.burstStart / 2
            shapes.append(self.lit(shape: ShapeDraw(center: Self.simdPoint(from: position(of: touch, at: touch.start + age)), outerRadius: Float(radius),
                                                    strokeWidth: Float(radius + 1), fill: .zero,
                                                    stroke: paint.premultiplied(opacity: look.outlineOpacity * self.flicker(age: age)))))
            return
        }

        let progress = Self.clamp(value: (age - travel) / settings.burstLength)
        let outer = look.touchSize * (settings.burstStart + (settings.burstEnd - settings.burstStart) * Self.easeOut(value: progress)) / 2
        let hole = 1 - pow(1 - progress, settings.burstHoleSpeed)
        let stroke = outer * (1 - hole)
        let opacity = progress < 0.5 ? 1 : 1 - (progress - 0.5) / 0.5

        if stroke < 0.25 || opacity <= 0.01 {
            return
        }

        shapes.append(self.lit(shape: ShapeDraw(center: Self.simdPoint(from: touch.to), outerRadius: Float(outer), strokeWidth: Float(stroke),
                                                fill: .zero, stroke: paint.premultiplied(opacity: look.outlineOpacity * opacity))))
    }

    // A ring of fire around the finger: fire fronts light it (the shader works out where they
    // are from the touch's age), it smolders while the finger is down, then burns out. On a swipe
    // it travels with the finger. Fire is fire-colored: the style's color isn't used.
    private func drawFire(touch: Touch, now: Double, age: Double, into frame: inout TouchFrame) {
        let look = self.style
        let settings = look.settings
        let radius = look.touchSize / 2
        let lift = liftTime(of: touch, look: look)

        if touch.kind == .swipe && settings.fireTrail > 0 {
            self.drawFireTrail(touch: touch, now: now, age: age, lift: lift, into: &frame)
        }

        frame.fires.append(FireDraw(center: Self.simdPoint(from: self.position(of: touch, at: now)), radius: Float(radius),
                                    reach: Float(radius * settings.fireReach), time: Float(now), age: Float(age),
                                    travel: Float(settings.fireTravel), burnStart: Float(self.fireBurnStart(lift: lift)),
                                    burnout: Float(settings.fireBurnout), mode: settings.fireMode, textureSize: Float(radius * 0.5)))
    }

    // Flames along the path the finger took, hottest where it just was. They die down behind
    // it, and the whole trail burns out with the ring.
    private func drawFireTrail(touch: Touch, now: Double, age: Double, lift: Double, into frame: inout TouchFrame) {
        let look = self.style
        let settings = look.settings
        let radius = look.touchSize / 2
        let head = min(age, self.travelTime(of: touch))
        let tail = max(0, head - settings.fireTrail * 4)
        let burnStart = self.fireBurnStart(lift: lift)
        let allOut = 1 - Self.smoothstep(from: burnStart, to: burnStart + settings.fireBurnout, value: age)
        let steps = 48

        if head <= tail || allOut <= 0 {
            return
        }

        var points: [SIMD4<Float>] = []

        for step in 0...steps {
            let then = tail + (head - tail) * Double(step) / Double(steps)
            let heat = exp(-(age - then) / settings.fireTrail) * allOut
            let point = Self.simdPoint(from: self.position(of: touch, at: touch.start + then))
            points.append(SIMD4<Float>(point.x, point.y, Float(heat), 0))
        }

        let reach = Float(radius * settings.fireReach * 1.2)
        var low = SIMD2<Float>(points[0].x, points[0].y)
        var high = low

        for point in points {
            low = simd_min(low, SIMD2<Float>(point.x, point.y))
            high = simd_max(high, SIMD2<Float>(point.x, point.y))
        }

        // The flames reach `reach` down and further up (the shader's `upward`).
        low -= SIMD2<Float>(reach, reach * 1.7)
        high += SIMD2<Float>(reach, reach)

        frame.fireTrails.append(FireTrailDraw(low: low, high: high, first: UInt32(frame.trailPoints.count), count: UInt32(points.count),
                                              time: Float(now), reach: reach, textureSize: Float(radius * 0.5)))
        frame.trailPoints.append(contentsOf: points)
    }

    /// When a ring of fire starts to burn out: a dwell after the finger lifts and the fronts
    /// have lit the whole ring, whichever is later.
    private func fireBurnStart(lift: Double) -> Double {
        let settings = self.style.settings
        return max(lift, settings.fireTravel) + settings.fireDwell
    }

    private func drawPulse(at point: VideoPoint, age: Double, look: TouchStyle, paint: RGBColor, into shapes: inout [ShapeDraw]) {
        let pulse = look.pulse
        let progress = (age - pulse.delay) / pulse.length

        if progress < 0 || progress > 1 {
            return
        }

        let opacity = pulse.opacity * (1 - progress)

        if opacity <= 0.01 {
            return
        }

        let size = look.touchSize * (1 + (pulse.growth - 1) * Self.easeOut(value: progress))
        shapes.append(self.lit(shape: ShapeDraw(center: Self.simdPoint(from: point), outerRadius: Float(size / 2), strokeWidth: Float(size * pulse.width),
                                                fill: .zero, stroke: paint.premultiplied(opacity: opacity))))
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
            let headRadius = look.touchSize * scale * trail.width / 2
            let color = paint.premultiplied(opacity: trail.opacity * opacity)

            // A straight swipe is one tapered line. A drawn path is many short ones, so the trail
            // bends with it; each piece narrows and fades by how far back along the trail it is.
            let pieces = touch.path == nil ? 1 : 24

            for piece in 0..<pieces {
                let tailEnd = tailTime + (now - tailTime) * Double(piece) / Double(pieces)
                let headEnd = tailTime + (now - tailTime) * Double(piece + 1) / Double(pieces)
                let tailShare = (now - tailEnd) / trail.length
                let headShare = (now - headEnd) / trail.length
                shapes.append(self.lit(shape: ShapeDraw(lineFrom: Self.simdPoint(from: self.position(of: touch, at: tailEnd)),
                                                        to: Self.simdPoint(from: self.position(of: touch, at: headEnd)),
                                                        headRadius: Float(headRadius * (1 - trail.taper * headShare)),
                                                        tailRadius: Float(headRadius * (1 - trail.taper * tailShare)),
                                                        color: color * Float(1 - headShare), tailOpacity: Float((1 - tailShare) / max(1 - headShare, 0.001)))))
            }

        case .comet:
            self.drawComet(touch: touch, look: look, paint: paint, scale: scale, opacity: opacity, now: now, tailTime: tailTime, into: &shapes)

        case .dots:
            let count = max(trail.count, 1)

            for step in 1...count {
                let then = now - trail.length * Double(step) / Double(count)

                if then < touch.start {
                    break
                }

                let share = 1 - Double(step) / Double(count + 1)
                let radius = look.touchSize * scale * trail.width / 2 * (1 - trail.taper * (1 - share))
                shapes.append(ShapeDraw(center: Self.simdPoint(from: position(of: touch, at: then)), outerRadius: Float(radius), strokeWidth: 0,
                                        fill: paint.premultiplied(opacity: trail.opacity * opacity * share), stroke: .zero))
            }
        }
    }

    private func drawShockwave(touch: Touch, age: Double, into lenses: inout [LensDraw]) {
        guard let start = self.impactStart(of: touch, effect: .shockwave) else {
            return
        }

        let look = self.style
        let shockwave = look.shockwave
        let progress = (age - start) / max(shockwave.length, 0.05)

        if progress <= 0 || progress >= 1 {
            return
        }

        // Fast out of the gate, slowing as it goes, and fading as it slows.
        let width = look.touchSize * shockwave.width
        let front = look.touchSize * (0.3 + shockwave.reach * Self.easeOut(value: progress))
        let origin = self.position(of: touch, at: touch.start + start)
        var lens = LensDraw(center: Self.simdPoint(from: origin), radius: Float(front + width * 3), kind: .shockwave,
                            opacity: Float(1 - progress * progress))
        lens.first = Float(front)
        lens.second = Float(width)
        lens.third = Float(look.touchSize * shockwave.strength * (1 - progress))
        lens.fourth = Float(shockwave.split * 0.5)
        lenses.append(lens)
    }

    private func drawGlitch(touch: Touch, age: Double, into lenses: inout [LensDraw]) {
        guard let start = self.impactStart(of: touch, effect: .glitch) else {
            return
        }

        let look = self.style
        let glitch = look.glitch
        let progress = (age - start) / max(glitch.length, 0.05)

        if progress <= 0 || progress >= 1 {
            return
        }

        // It flickers 20 times a second: each step picks new slices, and some steps go quiet.
        let step = Int((age - start) * 20)
        let quiet = Self.random(seed: touch.start, index: step, salt: 30) < 0.25
        let strength = (1 - progress) * (quiet ? 0.15 : 1)
        let width = look.touchSize * glitch.size
        let origin = self.position(of: touch, at: touch.start + start)
        var lens = LensDraw(center: Self.simdPoint(from: origin), radius: Float(width / 2), kind: .glitch, opacity: 1)
        lens.first = Float(strength)
        lens.second = Float(step)
        lens.third = Float(width * glitch.shift)
        lens.fourth = Float(look.touchSize * glitch.split)
        lens.sixth = Float(look.touchSize * 0.08)
        lenses.append(lens)
    }

    // Presses in as the finger lands, holds while it's down, and springs back with a wobble as it
    // lifts (overshooting into a bulge). It follows the finger.
    private func drawDent(touch: Touch, now: Double, age: Double, into lenses: inout [LensDraw]) {
        let look = self.style

        if !look.isOn(effect: .dent) {
            return
        }

        let dent = look.dent
        let lift = self.liftTime(of: touch, look: look)
        var depth: Double

        if age < lift {
            depth = dent.depth * Self.easeOut(value: age / Self.dentPress)
        } else {
            let since = age - lift

            if since >= Self.dentSettle {
                return
            }

            // A damped spring: each quarter-second swing is `wobble` times the last.
            let period = 0.25
            let damping = -log(max(dent.wobble, 0.01)) / period
            let pressed = dent.depth * Self.easeOut(value: lift / Self.dentPress)
            depth = pressed * exp(-damping * since) * cos(2 * Double.pi * since / period)
        }

        let center = Self.simdPoint(from: self.position(of: touch, at: now))
        var lens = LensDraw(center: center, radius: Float(look.touchSize * dent.size / 2), kind: .dent, opacity: 1)
        lens.first = Float(depth)
        lens.second = Float(dent.shade)
        lenses.append(lens)
    }

    // Along the last stretch of a swipe's path, dragging the app toward the finger. After the
    // finger lifts, the drag eases off.
    private func drawSmear(touch: Touch, age: Double, into lenses: inout [LensDraw]) {
        let look = self.style

        if !look.isOn(effect: .smear) || touch.kind != .swipe {
            return
        }

        let smear = look.smear
        let travel = self.travelTime(of: touch)
        let settling = Self.clamp(value: (age - travel) / max(smear.settle, 0.05))

        if settling >= 1 {
            return
        }

        let headTime = min(age, travel)
        let head = self.position(of: touch, at: touch.start + headTime)
        let tail = self.position(of: touch, at: touch.start + max(headTime - smear.length, 0))
        let width = look.touchSize * smear.width
        let center = SIMD2<Float>(Float((head.x + tail.x) / 2), Float((head.y + tail.y) / 2))
        let span = hypot(head.x - tail.x, head.y - tail.y)

        if span < 1 {
            return
        }

        var lens = LensDraw(center: center, radius: Float(span / 2 + width * 1.5), kind: .smear, opacity: 1)
        lens.first = Float(look.touchSize * smear.amount * (1 - Self.easeOut(value: settling)))
        lens.second = Float(width)
        lens.third = Float(head.x)
        lens.fourth = Float(head.y)
        lens.fifth = Float(tail.x)
        lens.sixth = Float(tail.y)
        lenses.append(lens)
    }

    // MARK: - Sparks

    /// Seconds into the touch when its sparks fly in one burst, or nil if it has none that way:
    /// as the finger lands on a tap or long press, and as a Ring Burst bursts (after its swipe
    /// has streamed them, see `streamsSparks`).
    private func sparksStart(of touch: Touch) -> Double? {
        let look = self.style

        if !look.isOn(effect: .sparks) {
            return nil
        }

        if look.indicator == .ringBurst {
            return self.burstDelay(of: touch)
        }

        return touch.kind == .swipe ? nil : 0
    }

    /// Whether sparks stream off the finger for the whole of this touch: a swipe moves the
    /// moment the finger lands, so a burst there would be left behind unseen. A Ring Burst's dot
    /// streams them too, then bursts with more where it lifts.
    private func streamsSparks(touch: Touch) -> Bool {
        return self.style.isOn(effect: .sparks) && touch.kind == .swipe
    }

    // A burst of streaks flying out from the edge of the touch, each its own direction, speed
    // and life (fixed per touch, so a frame always draws the same).
    private func drawSparks(touch: Touch, age: Double, start: Double, paint: RGBColor, into shapes: inout [ShapeDraw]) {
        let sparks = self.style.sparks
        let center = touch.kind == .tap ? touch.to : self.position(of: touch, at: touch.start + start)
        let count = max(sparks.count, 1)

        for index in 0..<count {
            let life = sparks.life * (0.6 + 0.4 * Self.random(seed: touch.start, index: index, salt: 1))
            let angle = 2 * Double.pi * (Double(index) + 0.8 * Self.random(seed: touch.start, index: index, salt: 2)) / Double(count)
            let speed = 0.55 + 0.45 * Self.random(seed: touch.start, index: index, salt: 3)
            self.drawSpark(center: center, angle: angle, speed: speed, progress: (age - start) / life, paint: paint, into: &shapes)
        }
    }

    // Sparks thrown off the finger the whole time it moves, backward against its travel and
    // fanned out, like a grinder on metal. They come from fixed moments along the swipe (about
    // four times `count` a second), so each keeps its path from frame to frame.
    private func drawSparkStream(touch: Touch, age: Double, paint: RGBColor, into shapes: inout [ShapeDraw]) {
        let sparks = self.style.sparks
        let spacing = 1 / (Double(max(sparks.count, 1)) * 4)
        let travel = self.travelTime(of: touch)
        let first = max(0, Int((age - sparks.life) / spacing))
        let last = Int(min(age, travel) / spacing)

        if last < first {
            return
        }

        for slot in first...last {
            let thrown = Double(slot) * spacing
            let life = sparks.life * (0.5 + 0.5 * Self.random(seed: touch.start, index: slot, salt: 1))
            let progress = (age - thrown) / life

            if progress <= 0 || progress >= 1 {
                continue
            }

            // Backward: the way the finger came from, give or take 50°.
            let here = self.position(of: touch, at: touch.start + thrown)
            let before = self.position(of: touch, at: touch.start + max(thrown - 0.03, 0))
            let after = self.position(of: touch, at: touch.start + thrown + 0.03)
            let back = atan2(before.y - after.y, before.x - after.x)
            let fan = (Self.random(seed: touch.start, index: slot, salt: 2) - 0.5) * 1.75
            let speed = 0.4 + 0.6 * Self.random(seed: touch.start, index: slot, salt: 3)
            self.drawSpark(center: here, angle: back + fan, speed: speed, progress: progress, paint: paint, into: &shapes)
        }
    }

    // One spark: a short streak that slows down, drops a little and fades, white-hot at first
    // and cooling to the style's color.
    private func drawSpark(center: VideoPoint, angle: Double, speed: Double, progress: Double, paint: RGBColor, into shapes: inout [ShapeDraw]) {
        if progress <= 0 || progress >= 1 {
            return
        }

        let look = self.style
        let head = self.sparkPoint(center: center, angle: angle, speed: speed, progress: progress)
        let tail = self.sparkPoint(center: center, angle: angle, speed: speed, progress: max(progress - 0.12, 0))
        let width = look.touchSize * look.sparks.size / 2 * (1 - progress * 0.5)
        let heat = 1 - progress
        let color = RGBColor(red: paint.red + (1 - paint.red) * heat * 0.7,
                             green: paint.green + (1 - paint.green) * heat * 0.7,
                             blue: paint.blue + (1 - paint.blue) * heat * 0.7)
        var streak = ShapeDraw(lineFrom: tail, to: head, headRadius: Float(width), tailRadius: Float(width * 0.3),
                               color: color.premultiplied(opacity: 1 - progress * progress), tailOpacity: 0.2)
        streak.core = 0.8
        streak.bloom = Float(width * 4)
        streak.bloomOpacity = 0.7
        shapes.append(streak)
    }

    private func sparkPoint(center: VideoPoint, angle: Double, speed: Double, progress: Double) -> SIMD2<Float> {
        let size = self.style.touchSize
        let distance = size * (0.3 + self.style.sparks.reach * speed * Self.easeOut(value: progress))
        let drop = size * 0.25 * progress * progress
        return SIMD2<Float>(Float(center.x + cos(angle) * distance), Float(center.y + sin(angle) * distance + drop))
    }

    // MARK: - Glint

    /// Seconds into the touch when its glint twinkles, or nil if it has none: as the finger lands
    /// on a tap or long press, as it lifts from a swipe (a swipe moves the moment it lands), and as
    /// a Ring Burst bursts.
    private func glintStart(of touch: Touch) -> Double? {
        let look = self.style

        if !look.isOn(effect: .glint) {
            return nil
        }

        if look.indicator == .ringBurst {
            return self.burstDelay(of: touch)
        }

        return touch.kind == .swipe ? self.travelTime(of: touch) : 0.03
    }

    // A four-point star on the top right of the ring's edge: four long arms and four short
    // diagonal ones, each a tapering line of white-hot light. It flares up and dies away,
    // turning a little.
    private func drawGlint(touch: Touch, age: Double, start: Double, scale: Double, paint: RGBColor, into shapes: inout [ShapeDraw]) {
        let look = self.style
        let glint = look.glint
        let progress = (age - start) / glint.life

        if progress <= 0 || progress >= 1 {
            return
        }

        let flare = pow(sin(Double.pi * progress), 0.7)
        let ring = look.indicator == .ringBurst ? look.touchSize * look.settings.burstStart / 2 : look.touchSize * scale / 2
        let finger = self.position(of: touch, at: touch.start + start)
        let center = SIMD2<Float>(Float(finger.x + ring * cos(-Double.pi / 4)), Float(finger.y + ring * sin(-Double.pi / 4)))
        let length = look.touchSize * glint.size / 2 * flare
        let width = look.touchSize * 0.022 * flare
        let turn = glint.spin * Double.pi / 180 * progress
        let color = RGBColor(red: 0.3 * paint.red + 0.7, green: 0.3 * paint.green + 0.7, blue: 0.3 * paint.blue + 0.7)
            .premultiplied(opacity: 1)

        for arm in 0..<8 {
            let long = arm % 2 == 0
            let angle = turn + Double(arm) * Double.pi / 4
            let reach = long ? length : length * 0.45
            let tip = center + SIMD2<Float>(Float(cos(angle) * reach), Float(sin(angle) * reach))
            var line = ShapeDraw(lineFrom: tip, to: center, headRadius: Float(long ? width : width * 0.7), tailRadius: Float(width * 0.12),
                                 color: color, tailOpacity: 0.15)
            line.core = 1
            line.bloom = Float(width * 5)
            line.bloomOpacity = 0.8
            shapes.append(line)
        }

        var heart = ShapeDraw(center: center, outerRadius: Float(width * 7), strokeWidth: 0, fill: color, stroke: .zero)
        heart.radiant = 1
        heart.falloff = 6
        shapes.append(heart)
    }

    // MARK: - Charge

    /// Whether this touch charges: taps and long presses, with Charge on. (A swipe moves the
    /// moment it lands, so there's nothing to gather around.)
    private func charges(touch: Touch) -> Bool {
        return self.style.isOn(effect: .charge) && touch.kind != .swipe
    }

    /// How charged a touch is, 0 to 1, this many seconds in. A tap charges fully in its brief
    /// hold; a long press over `fullAfter`, so a longer press flashes brighter.
    private func chargeLevel(touch: Touch, age: Double, lift: Double) -> Double {
        let full = touch.kind == .tap ? lift : self.style.charge.fullAfter
        return Self.clamp(value: age / max(full, 0.05))
    }

    // While the finger is held: light fills the touch from the middle out, and motes of light
    // spiral in from outside, faster and brighter as it charges.
    private func drawCharging(touch: Touch, at point: VideoPoint, age: Double, lift: Double, paint: RGBColor, into shapes: inout [ShapeDraw]) {
        let look = self.style
        let level = self.chargeLevel(touch: touch, age: age, lift: lift)
        let center = Self.simdPoint(from: point)
        var light = ShapeDraw(center: center, outerRadius: Float(look.touchSize / 2 * (0.2 + 0.8 * level)), strokeWidth: 0,
                              fill: paint.premultiplied(opacity: 0.35 + 0.55 * level), stroke: .zero)
        light.radiant = Float(0.3 + 0.7 * level)
        light.falloff = 2
        shapes.append(light)

        let motes = max(look.charge.motes, 0)
        let period = 0.55 - 0.25 * level

        for mote in 0..<motes {
            let phase = (age / period + Double(mote) / Double(max(motes, 1))).truncatingRemainder(dividingBy: 1)
            let angle = 2 * Double.pi * Self.random(seed: touch.start, index: mote, salt: 20) + phase * 1.2
            let distance = look.touchSize * (0.95 - 0.45 * phase)
            let radius = look.touchSize * 0.018 * (0.6 + 0.4 * level)
            let spot = center + SIMD2<Float>(Float(cos(angle) * distance), Float(sin(angle) * distance))
            var dot = ShapeDraw(center: spot, outerRadius: Float(radius), strokeWidth: 0,
                                fill: paint.premultiplied(opacity: sin(Double.pi * phase) * (0.4 + 0.6 * level)), stroke: .zero)
            dot.core = 1
            dot.bloom = Float(radius * 4)
            dot.bloomOpacity = 0.7
            shapes.append(dot)
        }
    }

    // As the finger lifts: the gathered light flashes out in a burst of light and a ring,
    // brighter the more it charged.
    private func drawFlash(touch: Touch, at point: VideoPoint, age: Double, lift: Double, paint: RGBColor, into shapes: inout [ShapeDraw]) {
        let look = self.style
        let charge = look.charge
        let progress = (age - lift) / max(charge.flashLength, 0.05)

        if progress < 0 || progress >= 1 {
            return
        }

        let level = self.chargeLevel(touch: touch, age: lift, lift: lift)
        let center = Self.simdPoint(from: point)
        let radius = look.touchSize / 2 * (1 + (charge.flash - 1) * Self.easeOut(value: progress))
        let strength = level * (1 - progress)
        var light = ShapeDraw(center: center, outerRadius: Float(radius), strokeWidth: 0,
                              fill: paint.premultiplied(opacity: 0.9 * strength * (1 - progress)), stroke: .zero)
        light.radiant = 1
        light.falloff = 2.5
        shapes.append(light)

        var ring = ShapeDraw(center: center, outerRadius: Float(radius), strokeWidth: Float(look.touchSize * 0.03 * (1 - progress) + 1),
                             fill: .zero, stroke: paint.premultiplied(opacity: strength))
        ring.core = 0.8
        ring.bloom = Float(look.touchSize * 0.25)
        ring.bloomOpacity = 0.7
        shapes.append(ring)
    }

    // MARK: - Comet

    // A glowing streak, white-hot near the finger and tapering behind it, shedding sparkles
    // that drift off it, twinkle and fade.
    private func drawComet(touch: Touch, look: TouchStyle, paint: RGBColor, scale: Double, opacity: Double, now: Double, tailTime: Double,
                           into shapes: inout [ShapeDraw]) {
        let trail = look.trail
        let headRadius = look.touchSize * scale * trail.width / 2
        let color = paint.premultiplied(opacity: trail.opacity * opacity)
        let pieces = 24

        for piece in 0..<pieces {
            let tailEnd = tailTime + (now - tailTime) * Double(piece) / Double(pieces)
            let headEnd = tailTime + (now - tailTime) * Double(piece + 1) / Double(pieces)
            let tailShare = (now - tailEnd) / trail.length
            let headShare = (now - headEnd) / trail.length
            var line = ShapeDraw(lineFrom: Self.simdPoint(from: self.position(of: touch, at: tailEnd)),
                                 to: Self.simdPoint(from: self.position(of: touch, at: headEnd)),
                                 headRadius: Float(headRadius * (1 - trail.taper * headShare)),
                                 tailRadius: Float(headRadius * (1 - trail.taper * tailShare)),
                                 color: color * Float(1 - headShare), tailOpacity: Float((1 - tailShare) / max(1 - headShare, 0.001)))
            line.core = Float(0.9 * (1 - headShare))
            line.bloom = Float(headRadius * 3)
            line.bloomOpacity = 0.8
            shapes.append(line)
        }

        if trail.sparkle <= 0 {
            return
        }

        // Sparkles are shed from fixed moments along the swipe, so each one keeps its place
        // from frame to frame. Each lives up to twice the trail's length.
        let spacing = 1.0 / 90
        let longest = trail.length * 2
        let travelEnd = touch.start + self.travelTime(of: touch)
        let first = max(0, Int(((now - longest) - touch.start) / spacing))
        let last = Int((min(now, travelEnd) - touch.start) / spacing)

        if last < first {
            return
        }

        for slot in first...last {
            let shed = touch.start + Double(slot) * spacing

            if Self.random(seed: touch.start, index: slot, salt: 10) > trail.sparkle {
                continue
            }

            let life = longest * (0.5 + 0.5 * Self.random(seed: touch.start, index: slot, salt: 11))
            let progress = (now - shed) / life

            if progress < 0 || progress >= 1 {
                continue
            }

            let angle = 2 * Double.pi * Self.random(seed: touch.start, index: slot, salt: 12)
            let drift = headRadius * (0.6 + 2.4 * Self.random(seed: touch.start, index: slot, salt: 13)) * (0.4 + progress)
            let origin = self.position(of: touch, at: shed)
            let point = SIMD2<Float>(Float(origin.x + cos(angle) * drift), Float(origin.y + sin(angle) * drift))
            let twinkle = 0.6 + 0.4 * sin((now - shed) * 40 + 6.28 * Self.random(seed: touch.start, index: slot, salt: 14))
            let radius = headRadius * 0.3 * (0.5 + Self.random(seed: touch.start, index: slot, salt: 15)) * (1 - progress)
            var sparkle = ShapeDraw(center: point, outerRadius: Float(max(radius, 0.6)), strokeWidth: 0,
                                    fill: paint.premultiplied(opacity: trail.opacity * opacity * (1 - progress) * twinkle), stroke: .zero)
            sparkle.fill = SIMD4<Float>(sparkle.fill.w, sparkle.fill.w, sparkle.fill.w, sparkle.fill.w) * 0.5 + sparkle.fill * 0.5
            sparkle.core = 1
            sparkle.bloom = Float(radius * 4)
            sparkle.bloomOpacity = 0.6
            shapes.append(sparkle)
        }
    }

    /// A fixed pseudo-random value in 0..<1 for one touch (`seed`, its start time), an index, and
    /// a salt that picks which property it's for. SplitMix64.
    static func random(seed: Double, index: Int, salt: Int) -> Double {
        var value = seed.bitPattern &+ UInt64(truncatingIfNeeded: index) &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(truncatingIfNeeded: salt) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        value = value ^ (value >> 31)
        return Double(value >> 11) / Double(UInt64(1) << 53)
    }

    // MARK: - Neon

    /// The shape drawn lit, if Neon or Plasma is on (Neon's light if both); otherwise unchanged (flat).
    private func lit(shape: ShapeDraw) -> ShapeDraw {
        let look = self.style
        var lit = shape

        if look.isOn(effect: .neon) {
            lit.core = Float(look.neon.core)
            lit.bloom = Float(look.touchSize * look.neon.bloom)
            lit.bloomOpacity = Float(look.neon.bloomOpacity)
        } else if look.isOn(effect: .plasma) {
            lit.core = Float(look.plasma.core)
            lit.bloom = Float(look.touchSize * look.plasma.bloom)
            lit.bloomOpacity = 0.7
        }

        return lit
    }

    /// How brightly the light is on as it switches on: a neon tube striking stutters off and on
    /// for its first few frames. Always 1 when Neon is off or doesn't flicker.
    func flicker(age: Double) -> Double {
        let neon = self.style.neon

        if !self.style.isOn(effect: .neon) || neon.flicker <= 0 {
            return 1
        }

        // On, off, on, dim, on: a fixed pattern in steps of about one video frame.
        let pattern: [Double] = [1, 0.1, 0.85, 0.35, 1]
        let step = Int(age / 0.033)

        if step < 0 || step >= pattern.count {
            return 1
        }

        return 1 - neon.flicker * (1 - pattern[step])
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

    static func smoothstep(from low: Double, to high: Double, value: Double) -> Double {
        let share = clamp(value: (value - low) / (high - low))
        return share * share * (3 - 2 * share)
    }

    static func clamp(value: Double) -> Double {
        return min(max(value, 0), 1)
    }

    static func simdPoint(from point: VideoPoint) -> SIMD2<Float> {
        return SIMD2<Float>(Float(point.x), Float(point.y))
    }
}

/// Every touch in a recording, drawn in one style.
public struct TouchOverlay: Sendable {
    public var touches: [Touch]
    public var drawer: TouchDrawer

    public init(touches: [Touch], style: TouchStyle = TouchStyle()) {
        self.touches = touches
        self.drawer = TouchDrawer(style: style)
    }

    /// What to draw at one moment in the video, in drawing order. Empty when nothing is on screen.
    public func frame(at now: Double) -> TouchFrame {
        var frame = TouchFrame()

        for touch in self.touches {
            self.drawer.draw(touch: touch, at: now, into: &frame)
        }

        return frame
    }
}
