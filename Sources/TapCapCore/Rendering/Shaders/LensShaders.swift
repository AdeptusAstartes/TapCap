//
//  LensShaders.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// What every distortion's shader shares (each distortion's own code lives in its effect's file,
/// see `Distortion`). A distortion redraws the footage under the touch, bent its own way, so it
/// needs the footage as a texture. Its output is opaque app pixels (fading out at the edges), so
/// over the recording it replaces what's there.
extension Shaders {
    static let lenses = """
        // A corner of the square around a distortion, for its vertex function: just big enough to
        // hold a disc of `radius` around `center`.
        static ShapeVertex lensCorner(float2 center, float radius, uint vertexID, uint instanceID, float2 viewport) {
            float2 low = center - radius - 1.0;
            float2 high = center + radius + 1.0;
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

        // A fixed pseudo-random value in 0...1 for a cell and a step (an integer hash: see
        // fireHash in FireShaders.swift for why).
        static float lensHash(float a, float b) {
            uint2 q = uint2(int2(floor(float2(a, b))) + 32768) * uint2(1597334673u, 3812015801u);
            uint n = (q.x ^ q.y) * 1597334673u;
            return float(n) * (1.0 / 4294967295.0);
        }
        """
}
