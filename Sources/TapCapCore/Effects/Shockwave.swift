//
//  Shockwave.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// The Shockwave effect: one sharp ring of distortion races out from the touch, squeezing the
/// app as it passes, its edge split into colors. As the finger lands on a tap or long press,
/// where it lifts from a swipe, and as a dot opens into a ring.
public struct Shockwave: Distortion {
    public var enabled: Bool = false

    /// How hard it squeezes, as a fraction of the touch size.
    public var strength: Double = 0.12

    /// The ring's thickness, as a fraction of the touch size.
    public var width: Double = 0.14

    /// How far it races out, as a multiple of the touch size, and in how many seconds.
    public var reach: Double = 3.5
    public var length: Double = 0.5

    /// How much its edge splits into colors (0 is none).
    public var split: Double = 0.5

    public init() {
    }
}

/// One shockwave for the GPU. Matches `ShockwaveDraw` in its shader (32 bytes).
struct ShockwaveDraw: Equatable {
    var center: SIMD2<Float>
    var radius: Float
    var opacity: Float

    /// The ring's distance from the center, its thickness, and how hard it squeezes (pixels), and
    /// how much its edge splits into colors.
    var front: Float
    var width: Float
    var push: Float
    var split: Float
}

extension Shockwave {
    public static let effect = Effect.shockwave
    public static let title = "Shockwave"
    public static let styles: Set<IndicatorKind> = [.ring, .disc]

    public static var settingsPath: WritableKeyPath<EffectSettings, Shockwave> {
        return \.shockwave
    }

    public static var controls: [SettingControl] {
        return [
            .slider(id: "shockwave.strength", title: "Strength", \.effects.shockwave.strength, range: 0...0.4),
            .slider(id: "shockwave.width", title: "Wave thickness", \.effects.shockwave.width, range: 0.03...0.5),
            .slider(id: "shockwave.reach", title: "Distance", \.effects.shockwave.reach, range: 0.5...6, unit: "×"),
            .slider(id: "shockwave.length", title: "Duration", \.effects.shockwave.length, range: 0.15...1.5, unit: "s"),
            .slider(id: "shockwave.split", title: "Color split", \.effects.shockwave.split, range: 0...1)
        ]
    }

    public static let shaderSource = """
        struct ShockwaveDraw {
            float2 center;
            float radius;
            float opacity;
            float front;
            float width;
            float push;
            float split;
        };

        // One sharp ring squeezing the app as it passes (an odd-shaped pulse pushes pixels in front
        // of it out and behind it in), its edge split into colors, red furthest.
        static float4 shockwaveColor(ShockwaveDraw wave, float2 pixel, texture2d<float> footage) {
            float2 offset = pixel - wave.center;
            float distance = length(offset);
            float2 outward = distance > 0.001 ? offset / distance : float2(0.0);
            float x = (distance - wave.front) / max(wave.width, 1.0);
            float pulse = x * exp(-x * x) * 2.33;
            float push = wave.push * pulse;
            float split = wave.split * abs(pulse);
            float3 color;
            color.r = footageAt(footage, pixel - outward * push * (1.0 + split)).r;
            color.g = footageAt(footage, pixel - outward * push).g;
            color.b = footageAt(footage, pixel - outward * push * (1.0 - split)).b;
            float alpha = saturate(exp(-x * x * 0.5) * 2.0) * wave.opacity;
            return float4(saturate(color) * alpha, alpha);
        }

        vertex ShapeVertex shockwaveVertex(uint vertexID [[vertex_id]],
                                         uint instanceID [[instance_id]],
                                         constant ShockwaveDraw *draws [[buffer(0)]],
                                         constant float2 &viewport [[buffer(1)]]) {
            return lensCorner(draws[instanceID].center, draws[instanceID].radius, vertexID, instanceID, viewport);
        }

        fragment float4 shockwaveFragment(ShapeVertex in [[stage_in]],
                                       constant ShockwaveDraw *draws [[buffer(0)]],
                                       texture2d<float> footage [[texture(0)]]) {
            return shockwaveColor(draws[in.index], in.pixel, footage);
        }
        """

    public func endTime(of touch: Touch, in composer: TouchComposer) -> Double? {
        return composer.indicator.impactTime(of: touch, in: composer) + self.length
    }

    // Fast out of the gate, slowing as it goes, and fading as it slows.
    public func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        let start = moment.impactTime
        let progress = (moment.age - start) / max(self.length, 0.05)

        if progress <= 0 || progress >= 1 {
            return
        }

        let touchSize = moment.style.touchSize
        let width = touchSize * self.width
        let front = touchSize * (0.3 + self.reach * Motion.easeOut(value: progress))
        frame.add(distortion: Self.effect, draw: ShockwaveDraw(center: Motion.simdPoint(from: moment.position(at: start)), radius: Float(front + width * 3),
                                                               opacity: Float(1 - progress * progress), front: Float(front), width: Float(width),
                                                               push: Float(touchSize * self.strength * (1 - progress)), split: Float(self.split * 0.5)))
    }
}
