//
//  Plasma.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// The Plasma effect: the ring is drawn as turbulent energy flowing around it, which wobbles
/// the tube and swells and thins its light. Uses Neon's light when Neon is on too.
public struct Plasma: TouchEffect {
    public var enabled: Bool = false

    /// How turbulent it is (0 is a steady tube).
    public var turbulence: Double = 0.8

    /// How fast it flows around the ring, in radians a second.
    public var speed: Double = 2.5

    /// How white-hot the middle of the tube is, and how far its light blooms (a fraction of the
    /// touch size), when Neon isn't on.
    public var core: Double = 0.5
    public var bloom: Double = 0.3

    public init() {
    }
}

extension Plasma {
    public static let effect = Effect.plasma
    public static let title = "Plasma"
    public static let styles: Set<IndicatorKind> = [.ring]

    public static var settingsPath: WritableKeyPath<EffectSettings, Plasma> {
        return \.plasma
    }

    public static var controls: [SettingControl] {
        return [
            .slider(id: "plasma.turbulence", title: "Turbulence", \.effects.plasma.turbulence, range: 0...1),
            .slider(id: "plasma.speed", title: "Flow speed", \.effects.plasma.speed, range: 0...8),
            .slider(id: "plasma.core", title: "White-hot center", \.effects.plasma.core, range: 0...1),
            .slider(id: "plasma.bloom", title: "Glow size", \.effects.plasma.bloom, range: 0.05...0.8)
        ]
    }

    public static let shaderSource = """
        // Smooth value noise (an integer hash: see fireHash in FireShaders.swift for why).
        static float plasmaHash(float2 p) {
            uint2 q = uint2(int2(floor(p)) + 32768) * uint2(1597334673u, 3812015801u);
            uint n = (q.x ^ q.y) * 1597334673u;
            return float(n) * (1.0 / 4294967295.0);
        }

        static float plasmaNoise(float2 p) {
            float2 cell = floor(p);
            float2 f = fract(p);
            float2 u = f * f * (3.0 - 2.0 * f);
            float bottom = mix(plasmaHash(cell), plasmaHash(cell + float2(1, 0)), u.x);
            float top = mix(plasmaHash(cell + float2(0, 1)), plasmaHash(cell + float2(1, 1)), u.x);
            return mix(bottom, top, u.y);
        }

        // Four layers of noise, each finer and fainter, scaled to 0...1.
        static float plasmaFBM(float2 p) {
            float value = 0.0;
            float amplitude = 0.5;

            for (int i = 0; i < 4; i++) {
                value += amplitude * plasmaNoise(p);
                p = p * 2.03 + float2(3.1, 7.7);
                amplitude *= 0.5;
            }

            return value / 0.9375;
        }

        // The energy flowing around a ring at a pixel, 0...1. `fromMiddle` is how far the pixel is
        // from the middle of the ring's tube. The noise is read on a circle turning with time, so
        // there's no seam where the angle wraps around.
        static float plasmaFlow(ShapeDraw shape, float2 pixel, float middle, float halfWidth, float fromMiddle) {
            float2 offset = pixel - shape.center;
            float angle = atan2(offset.y, offset.x) - shape.time * shape.plasmaSpeed;
            float scale = max(halfWidth * 2.5, 4.0);
            float2 around = float2(cos(angle), sin(angle)) * (middle / scale);
            return plasmaFBM(around + float2(shape.time * 0.9, -shape.time * 0.6) + fromMiddle / scale * 0.8);
        }
        """

    /// Its own light, used when Neon isn't on (Neon lights outlines first).
    public func outlineLight(touchSize: Double) -> OutlineLight? {
        return OutlineLight(core: self.core, bloom: touchSize * self.bloom, bloomOpacity: 0.7)
    }

    /// The shapes' shader makes the flowing energy on lit rings (`plasmaFlow`).
    public func finish(shape: inout ShapeDraw) {
        shape.plasma = Float(self.turbulence)
        shape.plasmaSpeed = Float(self.speed)
    }
}
