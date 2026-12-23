//
//  TouchMoment.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// One touch at one moment in the video, worked out once and handed to the style and every
/// effect that draws it: how far along it is, where the finger is, and how the style looks
/// right now.
public struct TouchMoment {
    public let composer: TouchComposer
    public let touch: Touch

    /// Video seconds, and seconds since the touch started.
    public let now: Double
    public let age: Double

    /// Seconds after the touch started that the finger lifts.
    public let lift: Double

    /// How far the indicator has faded since the finger lifted, 0 to 1.
    public let fading: Double

    /// How strongly the indicator shows: fading out after the lift, and flickering on with Neon.
    public let opacity: Double

    /// The indicator's size, as a multiple of the touch size: growing in, and swelling as it fades.
    public let scale: Double

    /// Where the finger is.
    public let here: VideoPoint

    /// The color to paint with (Prism changes it; see `TouchEffect.paint(color:)`).
    public let paint: RGBColor

    /// The effects that are on, in drawing order.
    public let effects: [any TouchEffect]

    public var style: TouchStyle {
        return self.composer.style
    }

    /// The wake of light behind rings sent out one after another, as a fraction of the touch size (0 for none).
    public var wake: Double {
        return self.effects.map { effect in
            return effect.wake
        }.max() ?? 0
    }

    /// Seconds into the touch when effects that happen once start (see `Indicator.impactTime`).
    public var impactTime: Double {
        return self.composer.indicator.impactTime(of: self.touch, in: self.composer)
    }

    init(composer: TouchComposer, touch: Touch, now: Double) {
        let style = composer.style
        let age = now - touch.start
        let lift = composer.liftTime(of: touch)
        let fading = Motion.clamp(value: (age - lift) / style.timing.fadeOut)
        let effects = style.activeEffects
        var paint = style.rgbColor

        for effect in effects {
            paint = effect.paint(color: paint)
        }

        self.composer = composer
        self.touch = touch
        self.now = now
        self.age = age
        self.lift = lift
        self.fading = fading
        self.effects = effects
        self.paint = paint
        self.here = composer.position(of: touch, at: now)
        self.scale = composer.appearScale(age: age, timing: style.timing) * (1 + style.timing.swell * fading)
        self.opacity = (1 - fading) * Self.flicker(age: age, effects: effects)
    }

    /// Where the finger was this many seconds into the touch.
    public func position(at seconds: Double) -> VideoPoint {
        return self.composer.position(of: self.touch, at: self.touch.start + seconds)
    }

    /// How brightly the style shows this many seconds into the touch, as it switches on.
    public func flicker(age: Double) -> Double {
        return Self.flicker(age: age, effects: self.effects)
    }

    /// An outline, pulse, or line trail, lit by the first effect that lights outlines (Neon
    /// before Plasma); unchanged (flat) if none does.
    public func lit(outline: ShapeDraw) -> ShapeDraw {
        for effect in self.effects {
            if let light = effect.outlineLight(touchSize: self.style.touchSize) {
                var lit = outline
                lit.core = Float(light.core)
                lit.bloom = Float(light.bloom)
                lit.bloomOpacity = Float(light.bloomOpacity)
                return lit
            }
        }

        return outline
    }

    private static func flicker(age: Double, effects: [any TouchEffect]) -> Double {
        return effects.reduce(1) { brightness, effect in
            return brightness * effect.flicker(age: age)
        }
    }
}
