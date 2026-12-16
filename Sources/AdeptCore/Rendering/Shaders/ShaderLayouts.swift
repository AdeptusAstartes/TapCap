//
//  ShaderLayouts.swift
//  Adept
//
//  Created on 12/16/26.
//

/// The data each draw sends to the GPU. Every struct here must match its Swift twin byte for
/// byte (`ShapeDraw.swift`, `TouchFrame.swift`); tests check the Swift side's sizes.
extension Shaders {
    static let layouts = """
        #include <metal_stdlib>
        using namespace metal;

        // Must match ShapeDraw.swift.
        struct ShapeDraw {
            float2 center;
            float2 tail;
            float outerRadius;
            float strokeWidth;
            float softness;
            float tailRadius;
            float4 fill;
            float4 stroke;
            float tailOpacity;
            float innerSoftness;
            float core;
            float bloom;
            float bloomOpacity;
            float radiant;
            float falloff;
            float shimmer;
            float time;
            float prism;
            float prismSpeed;
            float prismBands;
            float plasma;
            float plasmaSpeed;
            float padding[2];
        };


        // Must match FireDraw in TouchFrame.swift.
        struct FireDraw {
            float2 center;
            float radius;
            float reach;
            float time;
            float age;
            float travel;
            float burnStart;
            float burnout;
            float mode;
            float textureSize;
            float padding;
        };


        // Must match FireTrailDraw in TouchFrame.swift.
        struct FireTrailDraw {
            float2 low;
            float2 high;
            uint first;
            uint count;
            float time;
            float reach;
            float textureSize;
            float padding;
        };


        // Must match LensDraw in TouchFrame.swift.
        struct LensDraw {
            float2 center;
            float radius;
            float kind;
            float opacity;
            float first;
            float second;
            float third;
            float fourth;
            float fifth;
            float sixth;
            float padding;
        };

        // What every shape's vertex hands its fragment: the pixel in video coordinates, and
        // which shape (or fire) it belongs to.
        struct ShapeVertex {
            float4 position [[position]];
            float2 pixel;
            uint index [[flat]];
        };

        """
}
