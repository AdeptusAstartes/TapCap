//
//  Glass.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// The Glass effect: a lens under the finger that magnifies the app and bends it strongly
/// near its rim, where colors fringe a little, with light along the rim. It follows the finger,
/// and appears and fades with the indicator.
public struct Glass: Distortion {
    public var enabled: Bool = false

    /// The lens's size, as a multiple of the touch size.
    public var size: Double = 1.1

    /// How much it magnifies (1 is not at all).
    public var magnify: Double = 1.3

    /// How strongly the rim bends what's under it, as a fraction of the lens's size.
    public var refraction: Double = 0.12

    /// Color fringes at the rim (0 is none).
    public var fringe: Double = 0.4

    /// Light along the rim (0 is none).
    public var highlight: Double = 0.6

    public init() {
    }
}

/// One glass lens for the GPU. Matches `GlassDraw` in its shader (32 bytes).
struct GlassDraw: Equatable {
    var center: SIMD2<Float>
    var radius: Float
    var opacity: Float

    /// How much it magnifies, how far its rim bends (pixels), color fringes, and the rim's light.
    var magnify: Float
    var refraction: Float
    var fringe: Float
    var highlight: Float
}

extension Glass {
    public static let effect = Effect.glass
    public static let title = "Glass"
    public static let styles: Set<IndicatorKind> = [.ring, .disc]

    public static var settingsPath: WritableKeyPath<EffectSettings, Glass> {
        return \.glass
    }

    public static var controls: [SettingControl] {
        return [
            .slider(id: "glass.size", title: "Lens size", \.effects.glass.size, range: 0.5...2.5, unit: "×"),
            .slider(id: "glass.magnify", title: "Magnify", \.effects.glass.magnify, range: 1...2.5, unit: "×"),
            .slider(id: "glass.refraction", title: "Rim bend", \.effects.glass.refraction, range: 0...0.4),
            .slider(id: "glass.fringe", title: "Color fringe", \.effects.glass.fringe, range: 0...1),
            .slider(id: "glass.highlight", title: "Rim light", \.effects.glass.highlight, range: 0...1)
        ]
    }

    public static let shaderSource = """
        struct GlassDraw {
            float2 center;
            float radius;
            float opacity;
            float magnify;
            float refraction;
            float fringe;
            float highlight;
        };

        // Magnifies the middle, and near the rim (where thick glass bends light the most) pulls the
        // footage inward, a little more for red than blue, so colors fringe. Light runs along the
        // top left of the rim.
        static float4 glassColor(GlassDraw glass, float2 pixel, texture2d<float> footage) {
            float2 offset = pixel - glass.center;
            float r = length(offset) / max(glass.radius, 1.0);

            if (r >= 1.0) {
                return float4(0.0);
            }

            float2 outward = r > 0.0001 ? normalize(offset) : float2(0.0);
            float edge = pow(r, 4.0);
            float2 magnified = glass.center + offset / max(glass.magnify, 0.1);
            float2 bend = outward * glass.refraction * edge;
            float fringe = glass.fringe * 0.25;
            float3 color;
            color.r = footageAt(footage, magnified - bend * (1.0 + fringe)).r;
            color.g = footageAt(footage, magnified - bend).g;
            color.b = footageAt(footage, magnified - bend * (1.0 - fringe)).b;

            float rim = smoothstep(0.8, 1.0, r);
            float facing = saturate(dot(outward, normalize(float2(-1.0, -1.0))));
            color += rim * facing * glass.highlight * 0.6;
            color += rim * 0.05;
            float alpha = (1.0 - smoothstep(0.97, 1.0, r)) * glass.opacity;
            return float4(saturate(color) * alpha, alpha);
        }

        vertex ShapeVertex glassVertex(uint vertexID [[vertex_id]],
                                         uint instanceID [[instance_id]],
                                         constant GlassDraw *draws [[buffer(0)]],
                                         constant float2 &viewport [[buffer(1)]]) {
            return lensCorner(draws[instanceID].center, draws[instanceID].radius, vertexID, instanceID, viewport);
        }

        fragment float4 glassFragment(ShapeVertex in [[stage_in]],
                                       constant GlassDraw *draws [[buffer(0)]],
                                       texture2d<float> footage [[texture(0)]]) {
            return glassColor(draws[in.index], in.pixel, footage);
        }
        """

    // Under the finger, appearing and fading with the indicator: it grows in, then fades after
    // the finger lifts, magnifying less as it fades.
    public func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        let style = moment.style
        let appear = Motion.clamp(value: moment.age / max(style.timing.popIn, 0.01))
        let opacity = (1 - moment.fading) * appear

        if opacity <= 0.005 {
            return
        }

        let scale = moment.composer.appearScale(age: moment.age, timing: style.timing)
        let radius = style.touchSize * self.size * scale / 2
        frame.add(distortion: Self.effect, draw: GlassDraw(center: Motion.simdPoint(from: moment.here), radius: Float(radius), opacity: Float(opacity),
                                                           magnify: Float(1 + (self.magnify - 1) * opacity), refraction: Float(radius * self.refraction * 2),
                                                           fringe: Float(self.fringe), highlight: Float(self.highlight)))
    }
}
