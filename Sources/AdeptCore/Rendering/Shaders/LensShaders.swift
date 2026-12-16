//
//  LensShaders.swift
//  Adept
//
//  Created on 12/16/26.
//

/// The distortion effects: Ripple, Glass, Dent, Shockwave, Smear and Glitch. Each redraws
/// the footage under the touch, bent its own way, so these need the footage as a texture. Their
/// output is opaque app pixels (fading out at the edges), so over the recording they replace
/// what's there.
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

        // A fixed pseudo-random value in 0...1 for a cell and a step (an integer hash: see
        // fireHash in FireShaders.swift for why).
        static float lensHash(float a, float b) {
            uint2 q = uint2(int2(floor(float2(a, b))) + 32768) * uint2(1597334673u, 3812015801u);
            uint n = (q.x ^ q.y) * 1597334673u;
            return float(n) * (1.0 / 4294967295.0);
        }

        // A dent: the screen sinks under the finger like a rubber sheet. The app is drawn in
        // toward the middle (a negative depth bulges it out, as it springs back), the hollow is
        // shaded, and its far rim catches the light.
        static float4 dentColor(LensDraw lens, float2 pixel, texture2d<float> footage) {
            float2 offset = pixel - lens.center;
            float r = length(offset) / max(lens.radius, 1.0);

            if (r >= 1.0) {
                return float4(0.0);
            }

            float profile = (1.0 - r * r) * (1.0 - r * r);
            float depth = lens.first;
            float3 color = footageAt(footage, lens.center + offset * (1.0 + depth * profile));
            float2 outward = r > 0.0001 ? normalize(offset) : float2(0.0);
            float slope = 4.0 * r * (1.0 - r * r);
            float facing = dot(outward, normalize(float2(1.0, 1.0)));
            color *= 1.0 - depth * profile * lens.second * 0.6;
            color += depth * slope * facing * lens.second * 0.25;
            float alpha = (1.0 - smoothstep(0.9, 1.0, r)) * lens.opacity;
            return float4(saturate(color) * alpha, alpha);
        }

        // A shockwave: one sharp ring squeezing the app as it passes (an odd-shaped pulse pushes
        // pixels in front of it out and behind it in), its edge split into colors, red furthest.
        static float4 shockwaveColor(LensDraw lens, float2 pixel, texture2d<float> footage) {
            float2 offset = pixel - lens.center;
            float distance = length(offset);
            float2 outward = distance > 0.001 ? offset / distance : float2(0.0);
            float x = (distance - lens.first) / max(lens.second, 1.0);
            float pulse = x * exp(-x * x) * 2.33;
            float push = lens.third * pulse;
            float split = lens.fourth * abs(pulse);
            float3 color;
            color.r = footageAt(footage, pixel - outward * push * (1.0 + split)).r;
            color.g = footageAt(footage, pixel - outward * push).g;
            color.b = footageAt(footage, pixel - outward * push * (1.0 - split)).b;
            float alpha = saturate(exp(-x * x * 0.5) * 2.0) * lens.opacity;
            return float4(saturate(color) * alpha, alpha);
        }

        // A smear: along the finger's recent path, the app is dragged toward the finger like wet
        // paint, hardest at the finger and across the middle of the band.
        static float4 smearColor(LensDraw lens, float2 pixel, texture2d<float> footage) {
            float2 head = float2(lens.third, lens.fourth);
            float2 tail = float2(lens.fifth, lens.sixth);
            float2 span = head - tail;
            float spanLength = max(length(span), 0.001);
            float along = clamp(dot(pixel - tail, span) / (spanLength * spanLength), 0.0, 1.0);
            float across = length(pixel - (tail + span * along)) / max(lens.second * 0.5, 1.0);
            float weight = exp(-across * across * 2.0) * pow(along, 0.6);
            float3 color = footageAt(footage, pixel - span / spanLength * lens.first * weight);
            float alpha = saturate(weight * 3.0) * lens.opacity;
            return float4(saturate(color) * alpha, alpha);
        }

        // A glitch: in a band around the touch twice as wide as it is tall, some horizontal slices
        // jump sideways and the colors split, all changing every flicker step.
        static float4 glitchColor(LensDraw lens, float2 pixel, texture2d<float> footage) {
            float2 offset = pixel - lens.center;
            float halfWidth = lens.radius;
            float halfHeight = lens.radius * 0.5;

            if (abs(offset.x) > halfWidth || abs(offset.y) > halfHeight) {
                return float4(0.0);
            }

            float step = lens.second;
            float slice = floor(pixel.y / max(lens.sixth, 1.0));
            float jumps = lensHash(slice, step) > 0.6 ? 1.0 : 0.0;
            float shift = (lensHash(slice, step + 17.0) - 0.5) * 2.0 * lens.third * jumps * lens.first;
            float split = lens.fourth * lens.first;
            float3 color;
            color.r = footageAt(footage, pixel + float2(shift + split, 0.0)).r;
            color.g = footageAt(footage, pixel + float2(shift, 0.0)).g;
            color.b = footageAt(footage, pixel + float2(shift - split, 0.0)).b;
            float edges = (1.0 - smoothstep(0.85, 1.0, abs(offset.x) / halfWidth)) * (1.0 - smoothstep(0.7, 1.0, abs(offset.y) / halfHeight));
            float alpha = edges * lens.opacity;
            return float4(saturate(color) * alpha, alpha);
        }

        fragment float4 lensFragment(ShapeVertex in [[stage_in]],
                                     constant LensDraw *lenses [[buffer(0)]],
                                     texture2d<float> footage [[texture(0)]]) {
            LensDraw lens = lenses[in.index];

            switch (int(lens.kind + 0.5)) {
            case 0:
                return rippleColor(lens, in.pixel, footage);

            case 1:
                return glassColor(lens, in.pixel, footage);

            case 2:
                return dentColor(lens, in.pixel, footage);

            case 3:
                return shockwaveColor(lens, in.pixel, footage);

            case 4:
                return smearColor(lens, in.pixel, footage);

            default:
                return glitchColor(lens, in.pixel, footage);
            }
        }
        """
}
