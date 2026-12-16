//
//  Shaders.swift
//  Adept
//
//  Created on 12/15/26.
//

// The Metal source is compiled at run time, so the `adept` binary needs no resource bundle
// next to it (SwiftPM puts compiled .metal files in a bundle, which a CLI can't carry easily).
enum Shaders {
    static let source = """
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
            float padding[2];
        };

        struct ShapeVertex {
            float4 position [[position]];
            float2 pixel;
            uint index [[flat]];
        };

        // Each shape is a rectangle just big enough to hold it, drawn as a 4-vertex strip.
        vertex ShapeVertex shapeVertex(uint vertexID [[vertex_id]],
                                       uint instanceID [[instance_id]],
                                       constant ShapeDraw *shapes [[buffer(0)]],
                                       constant float2 &viewport [[buffer(1)]]) {
            ShapeDraw shape = shapes[instanceID];
            float extent = max(shape.outerRadius, shape.tailRadius) + 1.0;
            float2 low = min(shape.center, shape.tail) - extent;
            float2 high = max(shape.center, shape.tail) + extent;
            float2 pixel = float2((vertexID & 1) ? high.x : low.x, (vertexID & 2) ? high.y : low.y);

            ShapeVertex out;
            out.position = float4(pixel.x / viewport.x * 2.0 - 1.0, 1.0 - pixel.y / viewport.y * 2.0, 0.0, 1.0);
            out.pixel = pixel;
            out.index = instanceID;
            return out;
        }

        // Signed distances: crisp edges get one pixel of antialiasing, soft edges fade over
        // `softness` pixels. The outline replaces the fill where they overlap.
        fragment float4 shapeFragment(ShapeVertex in [[stage_in]],
                                      constant ShapeDraw *shapes [[buffer(0)]]) {
            ShapeDraw shape = shapes[in.index];
            float2 span = shape.center - shape.tail;
            float spanLength = length(span);

            // A line: the nearest point on the segment from tail (0) to head (1).
            if (spanLength > 0.001) {
                float along = clamp(dot(in.pixel - shape.tail, span) / (spanLength * spanLength), 0.0, 1.0);
                float radius = mix(shape.tailRadius, shape.outerRadius, along);
                float distance = length(in.pixel - (shape.tail + span * along));
                float coverage = clamp(radius - distance + 0.5, 0.0, 1.0);
                return shape.fill * coverage * mix(shape.tailOpacity, 1.0, along);
            }

            float distance = length(in.pixel - shape.center);

            // Soft shapes (glows, halos): both edges fade along a smooth curve.
            if (shape.softness > 1.0 || shape.innerSoftness > 0.0) {
                float outerSoftness = max(shape.softness, 1.0);
                float insideOuter = 1.0 - smoothstep(shape.outerRadius - outerSoftness, shape.outerRadius, distance);
                float innerEdge = shape.outerRadius - shape.strokeWidth;
                float innerSoftness = max(shape.innerSoftness, 0.5);
                float insideInner = shape.strokeWidth > 0.0 ? 1.0 - smoothstep(innerEdge - innerSoftness, innerEdge + innerSoftness, distance) : insideOuter;
                insideInner = min(insideInner, insideOuter);
                return shape.fill * insideInner + shape.stroke * max(insideOuter - insideInner, 0.0);
            }

            float softness = 1.0;
            float insideOuter = clamp((shape.outerRadius - distance) / softness + 0.5 / softness, 0.0, 1.0);
            float insideInner = clamp(shape.outerRadius - shape.strokeWidth - distance + 0.5, 0.0, 1.0);

            if (shape.strokeWidth <= 0.0) {
                insideInner = insideOuter;
            }

            return shape.fill * min(insideInner, insideOuter) + shape.stroke * max(insideOuter - insideInner, 0.0);
        }
        """
}
