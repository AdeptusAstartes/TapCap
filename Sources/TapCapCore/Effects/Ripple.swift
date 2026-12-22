//
//  Ripple.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// The Ripple effect: a water ripple spreads out through the app's pixels, with light catching
/// its crests. As the finger lands on a tap or long press, where it lifts from a swipe, and as a
/// dot opens into a ring.
public struct WaterRipple: Distortion {
    public var enabled: Bool = false

    /// How far the water rises and falls, as a fraction of the touch size.
    public var strength: Double = 0.14

    /// The distance between crests, as a fraction of the touch size.
    public var wavelength: Double = 0.3

    /// How far it spreads, as a multiple of the touch size, and in how many seconds.
    public var reach: Double = 3
    public var length: Double = 1.1

    /// Light on the crests and shade in the troughs (0 is none).
    public var highlight: Double = 0.6

    public init() {
    }
}

/// One water ripple for the GPU. Matches `RippleDraw` in its shader (32 bytes).
struct RippleDraw: Equatable {
    var center: SIMD2<Float>

    /// How far the draw reaches, in pixels.
    var radius: Float
    var opacity: Float

    /// The wave front's distance from the center, the distance between crests, how far the water
    /// rises and falls (all pixels), and the light and shade on the waves.
    var front: Float
    var wavelength: Float
    var strength: Float
    var light: Float
}

extension WaterRipple {
    public static let effect = Effect.ripple
    public static let title = "Ripple"
    public static let styles: Set<IndicatorKind> = [.ring, .disc]

    public static var settingsPath: WritableKeyPath<EffectSettings, WaterRipple> {
        return \.ripple
    }

    public static var controls: [SettingControl] {
        return [
            .slider(id: "ripple.strength", title: "Wave height", \.effects.ripple.strength, range: 0...0.4),
            .slider(id: "ripple.wavelength", title: "Wave spacing", \.effects.ripple.wavelength, range: 0.05...0.6),
            .slider(id: "ripple.reach", title: "Distance", \.effects.ripple.reach, range: 0.5...5, unit: "×"),
            .slider(id: "ripple.length", title: "Duration", \.effects.ripple.length, range: 0.2...2, unit: "s"),
            .slider(id: "ripple.highlight", title: "Light and shade", \.effects.ripple.highlight, range: 0...1)
        ]
    }

    public static let shaderSource = """
        struct RippleDraw {
            float2 center;
            float radius;
            float opacity;
            float front;
            float wavelength;
            float strength;
            float light;
        };

        // A packet of waves around the front as it travels out. Each pixel shows the footage
        // pushed in or out along the slope of the water; crests catch the light and troughs fall
        // into shade.
        static float4 rippleColor(RippleDraw ripple, float2 pixel, texture2d<float> footage) {
            float2 offset = pixel - ripple.center;
            float distance = length(offset);
            float2 outward = distance > 0.001 ? offset / distance : float2(0.0);
            float wavelength = max(ripple.wavelength, 2.0);
            float x = distance - ripple.front;
            float band = wavelength * 1.8;
            float packet = exp(-(x * x) / (band * band));
            float phase = x / wavelength * 6.2831853;
            float slope = cos(phase) * packet;
            float3 color = footageAt(footage, pixel - outward * ripple.strength * slope);
            color *= 1.0 + sin(phase) * packet * ripple.light * 0.45;
            float alpha = saturate(packet * 2.5) * ripple.opacity;
            return float4(saturate(color) * alpha, alpha);
        }

        vertex ShapeVertex rippleVertex(uint vertexID [[vertex_id]],
                                         uint instanceID [[instance_id]],
                                         constant RippleDraw *draws [[buffer(0)]],
                                         constant float2 &viewport [[buffer(1)]]) {
            return lensCorner(draws[instanceID].center, draws[instanceID].radius, vertexID, instanceID, viewport);
        }

        fragment float4 rippleFragment(ShapeVertex in [[stage_in]],
                                       constant RippleDraw *draws [[buffer(0)]],
                                       texture2d<float> footage [[texture(0)]]) {
            return rippleColor(draws[in.index], in.pixel, footage);
        }
        """

    public func endTime(of touch: Touch, in composer: TouchComposer) -> Double? {
        return composer.indicator.impactTime(of: touch, in: composer) + self.length
    }

    // From where the touch happened, the wave front travels out at an even pace, fading as it goes.
    public func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        let start = moment.impactTime
        let progress = (moment.age - start) / max(self.length, 0.05)

        if progress <= 0 || progress >= 1 {
            return
        }

        let touchSize = moment.style.touchSize
        let wavelength = touchSize * self.wavelength
        let front = touchSize * (0.3 + self.reach * progress)
        frame.add(distortion: Self.effect, draw: RippleDraw(center: Motion.simdPoint(from: moment.position(at: start)),
                                                            radius: Float(front + wavelength * 5), opacity: Float(pow(1 - progress, 1.5)),
                                                            front: Float(front), wavelength: Float(wavelength),
                                                            strength: Float(touchSize * self.strength), light: Float(self.highlight)))
    }
}
