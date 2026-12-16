//
//  LensShaders.swift
//  Adept
//
//  Created on 12/16/26.
//

/// The effects that bend the app: Ripple and Glass. Each redraws the footage under the touch,
/// rippled or magnified, so these need the footage as a texture. Their output is
/// opaque app pixels (fading out at the edges), so over the recording they replace what's there.
extension Shaders {
    static let lenses = """
        vertex ShapeVertex lensVertex(uint vertexID [[vertex_id]],
                                      uint instanceID [[instance_id]],
                                      constant LensDraw *lenses [[buffer(0)]],
                                      constant float2 &viewport [[buffer(1)]]) {
            LensDraw lens = lenses[instanceID];
            float2 low = lens.center - lens.radius - 1.0;
            float2 high = lens.center + lens.radius + 1.0;
            float2 pixel = float2((vertexID & 1) ? high.x : low.x, (vertexID & 2) ? high.y : low.y);

            ShapeVertex out;
            out.position = float4(pixel.x / viewport.x * 2.0 - 1.0, 1.0 - pixel.y / viewport.y * 2.0, 0.0, 1.0);
            out.pixel = pixel;
            out.index = instanceID;
            return out;
        }

        // The footage at a pixel position (pixel centers are at .5).
        static float3 footageAt(texture2d<float> footage, float2 pixel) {
            constexpr sampler linear(filter::linear, address::clamp_to_edge);
            float2 size = float2(footage.get_width(), footage.get_height());
            return footage.sample(linear, pixel / size).rgb;
        }

        // A water ripple: a packet of waves around the front as it travels out. Each pixel shows
        // the footage pushed in or out along the slope of the water; crests catch the light and
        // troughs fall into shade.
        static float4 rippleColor(LensDraw lens, float2 pixel, texture2d<float> footage) {
            float2 offset = pixel - lens.center;
            float distance = length(offset);
            float2 outward = distance > 0.001 ? offset / distance : float2(0.0);
            float wavelength = max(lens.second, 2.0);
            float x = distance - lens.first;
            float band = wavelength * 1.8;
            float packet = exp(-(x * x) / (band * band));
            float phase = x / wavelength * 6.2831853;
            float slope = cos(phase) * packet;
            float3 color = footageAt(footage, pixel - outward * lens.third * slope);
            color *= 1.0 + sin(phase) * packet * lens.fourth * 0.45;
            float alpha = saturate(packet * 2.5) * lens.opacity;
            return float4(saturate(color) * alpha, alpha);
        }

        // A glass lens: magnifies the middle, and near the rim (where thick glass bends light the
        // most) pulls the footage inward, a little more for red than blue, so colors fringe. Light
        // runs along the top left of the rim.
        static float4 glassColor(LensDraw lens, float2 pixel, texture2d<float> footage) {
            float2 offset = pixel - lens.center;
            float r = length(offset) / max(lens.radius, 1.0);

            if (r >= 1.0) {
                return float4(0.0);
            }

            float2 outward = r > 0.0001 ? normalize(offset) : float2(0.0);
            float edge = pow(r, 4.0);
            float2 magnified = lens.center + offset / max(lens.first, 0.1);
            float2 bend = outward * lens.second * edge;
            float fringe = lens.third * 0.25;
            float3 color;
            color.r = footageAt(footage, magnified - bend * (1.0 + fringe)).r;
            color.g = footageAt(footage, magnified - bend).g;
            color.b = footageAt(footage, magnified - bend * (1.0 - fringe)).b;

            float rim = smoothstep(0.8, 1.0, r);
            float facing = saturate(dot(outward, normalize(float2(-1.0, -1.0))));
            color += rim * facing * lens.fourth * 0.6;
            color += rim * 0.05;
            float alpha = (1.0 - smoothstep(0.97, 1.0, r)) * lens.opacity;
            return float4(saturate(color) * alpha, alpha);
        }

        fragment float4 lensFragment(ShapeVertex in [[stage_in]],
                                     constant LensDraw *lenses [[buffer(0)]],
                                     texture2d<float> footage [[texture(0)]]) {
            LensDraw lens = lenses[in.index];

            if (lens.kind < 0.5) {
                return rippleColor(lens, in.pixel, footage);
            }

            return glassColor(lens, in.pixel, footage);
        }
        """
}
