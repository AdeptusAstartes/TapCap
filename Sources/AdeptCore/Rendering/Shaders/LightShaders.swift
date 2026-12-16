//
//  LightShaders.swift
//  Adept
//
//  Created on 12/16/26.
//

/// The lighting effects, as functions the shapes call: Neon's tubes of light and bloom (also
/// used by Plasma, Sparks, Glint, Charge and the Comet trail), Radiant, Plasma and Prism. Each
/// only adds light, so the overlay stays a transparent layer.
extension Shaders {
    static let light = """
        // Premultiplied `top` over `bottom`.
        static float4 over(float4 top, float4 bottom) {
            return top + bottom * (1.0 - top.a);
        }

        // MARK: Neon's tubes of light

        // A line drawn as a tube of light. `across` is how far from its middle a pixel is, as a
        // share of half its width (0 in the middle, 1 at its edge); the middle runs white-hot.
        static float4 litLine(float4 color, float across, float core) {
            float heat = core * pow(saturate(1.0 - across), 2.0);
            return float4(mix(color.rgb, float3(color.a), heat), color.a);
        }

        // The light a line sheds into the screen around it, `outside` pixels past its edge: a
        // tight bright glow plus a wide faint one, reaching zero at `bloom` pixels.
        static float bloomFalloff(float outside, float bloom) {
            float x = outside / max(bloom, 1.0);
            return (0.6 * exp(-6.0 * x) + 0.4 * exp(-2.5 * x)) * (1.0 - smoothstep(0.6, 1.0, x));
        }

        // MARK: Radiant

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

        // MARK: Plasma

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

        // MARK: Prism

        // A fully saturated color for a hue (0...1 around the color wheel).
        static float3 hueColor(float hue) {
            float3 k = fract(float3(hue) + float3(0.0, 2.0 / 3.0, 1.0 / 3.0));
            return saturate(abs(k * 6.0 - 3.0) - 1.0);
        }

        // Turns a finished color through the rainbow, around the shape and over time. The drawer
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
}
