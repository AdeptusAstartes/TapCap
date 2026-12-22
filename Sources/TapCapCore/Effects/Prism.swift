//
//  Prism.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// The Prism effect: the color turns through the rainbow, around the indicator and over time.
/// White-hot light (a neon core, a spark) stays white.
public struct Prism: TouchEffect {
    public var enabled: Bool = false

    /// How strongly (1 is full rainbow colors).
    public var amount: Double = 1

    /// Turns of the color wheel a second.
    public var speed: Double = 0.35

    /// Rainbows around the indicator.
    public var bands: Double = 1

    public init() {
    }
}

extension Prism {
    public static let effect = Effect.prism
    public static let title = "Prism"
    public static let styles: Set<IndicatorKind> = [.ring, .disc]

    /// It colors everything itself, so the style's color isn't used.
    public static let replacesColor = true

    public static var settingsPath: WritableKeyPath<EffectSettings, Prism> {
        return \.prism
    }

    public static var controls: [SettingControl] {
        return [
            .slider(id: "prism.amount", title: "Rainbow strength", \.effects.prism.amount, range: 0...1),
            .slider(id: "prism.speed", title: "Color speed", \.effects.prism.speed, range: 0...2),
            .slider(id: "prism.bands", title: "Rainbows", \.effects.prism.bands, range: 0...4)
        ]
    }

    public static let shaderSource = """
        // A fully saturated color for a hue (0...1 around the color wheel).
        static float3 hueColor(float hue) {
            float3 k = fract(float3(hue) + float3(0.0, 2.0 / 3.0, 1.0 / 3.0));
            return saturate(abs(k * 6.0 - 3.0) - 1.0);
        }

        // Turns a finished color through the rainbow, around the shape and over time. The composer
        // paints prism shapes pure red, so red is the hue to replace, and the other channels are
        // how much white-hot light (a neon core, a spark) is mixed in, which stays white.
        static float4 prismColor(ShapeDraw shape, float2 pixel, float4 color) {
            float2 offset = pixel - shape.center;
            float hue = atan2(offset.y, offset.x) / 6.2831853 * shape.prismBands + shape.time * shape.prismSpeed;
            float high = color.r;
            float low = min(color.g, color.b);
            float3 tinted = float3(low) + (high - low) * hueColor(hue);
            return float4(mix(color.rgb, tinted, shape.prism), color.a);
        }
        """

    /// Prism shapes are painted pure red, the hue the shader turns through the rainbow.
    public func paint(color: RGBColor) -> RGBColor {
        return RGBColor(red: 1, green: 0, blue: 0)
    }

    public func finish(shape: inout ShapeDraw) {
        shape.prism = Float(self.amount)
        shape.prismSpeed = Float(self.speed)
        shape.prismBands = Float(self.bands)
    }
}
