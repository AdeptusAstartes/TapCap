//
//  Radiant.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// The Radiant effect: a light source at the finger, white-hot in the middle and falling off like
/// real light, with a slow shimmer.
public struct Radiant: TouchEffect {
    public var enabled: Bool = false

    /// How white-hot the middle is (0 is the plain color, 1 is white).
    public var core: Double = 0.8

    /// How far the light reaches, as a multiple of the touch size.
    public var reach: Double = 1.1

    /// How tightly the light gathers in the middle (higher falls off faster).
    public var falloff: Double = 4

    public var opacity: Double = 0.9

    /// How much the light shimmers (0 is steady).
    public var shimmer: Double = 0.3

    public init() {
    }
}

extension Radiant {
    public static let effect = Effect.radiant
    public static let title = "Radiant"
    public static let styles: Set<IndicatorKind> = [.disc]

    public static var settingsPath: WritableKeyPath<EffectSettings, Radiant> {
        return \.radiant
    }

    public static var controls: [SettingControl] {
        return [
            .slider(id: "radiant.core", title: "White-hot center", \.effects.radiant.core, range: 0...1),
            .slider(id: "radiant.reach", title: "Light size", \.effects.radiant.reach, range: 0.3...2, unit: "×"),
            .slider(id: "radiant.falloff", title: "Focus", \.effects.radiant.falloff, range: 1...10),
            .slider(id: "radiant.opacity", title: "Opacity", \.effects.radiant.opacity, range: 0...1),
            .slider(id: "radiant.shimmer", title: "Shimmer", \.effects.radiant.shimmer, range: 0...1)
        ]
    }

    public static let shaderSource = """
        // A light source: falls off like light (an inverse square, eased to zero at the edge),
        // white-hot in the middle, with a slow shimmer turning around it.
        static float4 radiantColor(ShapeDraw shape, float2 pixel) {
            float2 offset = pixel - shape.center;
            float r = length(offset) / max(shape.outerRadius, 1.0);

            if (r >= 1.0) {
                return float4(0.0);
            }

            float a = shape.falloff;
            float edge = 1.0 / (1.0 + a * a);
            float light = (1.0 / (1.0 + (r * a) * (r * a)) - edge) / (1.0 - edge);
            float angle = atan2(offset.y, offset.x);
            float wave = sin(angle * 5.0 + shape.time * 3.0) * sin(angle * 3.0 - shape.time * 2.3 + r * 6.0);
            light *= 1.0 - shape.shimmer * 0.5 * (1.0 - wave) * smoothstep(0.0, 0.3, r);
            float heat = shape.radiant * exp(-r * r * 10.0);
            float4 color = shape.fill;
            return float4(mix(color.rgb, float3(color.a), heat), color.a) * light;
        }
        """

    /// The light, under the disc.
    public func drawBehind(moment: TouchMoment, into shapes: inout [ShapeDraw]) {
        if moment.opacity <= 0.01 {
            return
        }

        let size = moment.style.touchSize * moment.scale
        var light = ShapeDraw(center: Motion.simdPoint(from: moment.here), outerRadius: Float(size * self.reach), strokeWidth: 0,
                              fill: moment.paint.premultiplied(opacity: self.opacity * moment.opacity), stroke: .zero)
        light.radiant = Float(max(self.core, 0.001))
        light.falloff = Float(self.falloff)
        light.shimmer = Float(self.shimmer)
        shapes.append(light)
    }
}
