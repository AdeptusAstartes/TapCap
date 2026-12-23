//
//  ShapeShaders.swift
//  TapCap
//
//  Created on 12/15/26.
//

/// Discs, rings, and lines: every style but Fire, and the shapes effects add, flat or lit. Lit
/// shapes are tubes of light that bloom into the screen around them. A shape can also be a
/// radiant light (Radiant's `radiantColor`), and lit rings can flow with plasma (Plasma's
/// `plasmaFlow`), both defined in those effects' files. Each shape is drawn as a rectangle just
/// big enough to hold it, and the fragment works out each pixel from signed distances.
extension Shaders {
    static let shapes = """
        // Premultiplied `top` over `bottom`.
        static float4 over(float4 top, float4 bottom) {
            return top + bottom * (1.0 - top.a);
        }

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

        // Each shape is a rectangle just big enough to hold it, drawn as a 4-vertex strip.
        vertex ShapeVertex shapeVertex(uint vertexID [[vertex_id]],
                                       uint instanceID [[instance_id]],
                                       constant ShapeDraw *shapes [[buffer(0)]],
                                       constant float2 &viewport [[buffer(1)]]) {
            ShapeDraw shape = shapes[instanceID];
            float extent = max(shape.outerRadius, shape.tailRadius) + shape.bloom + 1.0;
            float2 low = min(shape.center, shape.tail) - extent;
            float2 high = max(shape.center, shape.tail) + extent;
            float2 pixel = float2((vertexID & 1) ? high.x : low.x, (vertexID & 2) ? high.y : low.y);

            ShapeVertex out;
            out.position = float4(pixel.x / viewport.x * 2.0 - 1.0, 1.0 - pixel.y / viewport.y * 2.0, 0.0, 1.0);
            out.pixel = pixel;
            out.index = instanceID;
            return out;
        }

        // A line from tail to head that narrows and fades toward its tail (swipe trails, sparks,
        // glints). Lit lines are tubes of light with a bloom.
        static float4 lineColor(ShapeDraw shape, float2 pixel) {
            float2 span = shape.center - shape.tail;
            float along = clamp(dot(pixel - shape.tail, span) / dot(span, span), 0.0, 1.0);
            float radius = mix(shape.tailRadius, shape.outerRadius, along);
            float distance = length(pixel - (shape.tail + span * along));
            float coverage = clamp(radius - distance + 0.5, 0.0, 1.0);
            float4 color = shape.fill * mix(shape.tailOpacity, 1.0, along);

            if (shape.bloom > 0.0) {
                float4 glow = color * shape.bloomOpacity * bloomFalloff(max(distance - radius, 0.0), shape.bloom);
                return over(litLine(color, distance / max(radius, 0.5), shape.core) * coverage, glow);
            }

            return color * coverage;
        }

        // A lit ring: the outline is a tube of light that blooms both ways, over the fill. With
        // Plasma, the tube wobbles and its light swells and thins with the flowing energy.
        static float4 litRingColor(ShapeDraw shape, float2 pixel, float distance) {
            float halfWidth = max(shape.strokeWidth * 0.5, 0.5);
            float middle = shape.outerRadius - halfWidth;
            float offsetFromMiddle = distance - middle;
            float4 stroke = shape.stroke;

            if (shape.plasma > 0.0) {
                float flow = plasmaFlow(shape, pixel, middle, halfWidth, offsetFromMiddle);
                offsetFromMiddle -= (flow - 0.5) * halfWidth * 1.6 * shape.plasma;
                stroke *= mix(1.0, 0.2 + 1.6 * flow, shape.plasma);

                // Brighter than opaque would break premultiplied alpha: scale back to it.
                if (stroke.a > 1.0) {
                    stroke /= stroke.a;
                }
            }

            float fromMiddle = abs(offsetFromMiddle);
            float tube = clamp(halfWidth - fromMiddle + 0.5, 0.0, 1.0);
            float4 lit = litLine(stroke, fromMiddle / halfWidth, shape.core) * tube;
            float4 glow = stroke * shape.bloomOpacity * bloomFalloff(max(fromMiddle - halfWidth, 0.0), shape.bloom);
            float4 inside = shape.fill * clamp(middle - distance + 0.5, 0.0, 1.0);
            return over(lit, over(glow, inside));
        }

        // A soft disc or ring (glows, halos): both edges fade along a smooth curve.
        static float4 softColor(ShapeDraw shape, float distance) {
            float outerSoftness = max(shape.softness, 1.0);
            float insideOuter = 1.0 - smoothstep(shape.outerRadius - outerSoftness, shape.outerRadius, distance);
            float innerEdge = shape.outerRadius - shape.strokeWidth;
            float innerSoftness = max(shape.innerSoftness, 0.5);
            float insideInner = shape.strokeWidth > 0.0 ? 1.0 - smoothstep(innerEdge - innerSoftness, innerEdge + innerSoftness, distance) : insideOuter;
            insideInner = min(insideInner, insideOuter);
            return shape.fill * insideInner + shape.stroke * max(insideOuter - insideInner, 0.0);
        }

        // A crisp disc with an outline: one pixel of antialiasing on each edge. The outline
        // replaces the fill where they overlap.
        static float4 flatColor(ShapeDraw shape, float distance) {
            float insideOuter = clamp(shape.outerRadius - distance + 0.5, 0.0, 1.0);
            float insideInner = clamp(shape.outerRadius - shape.strokeWidth - distance + 0.5, 0.0, 1.0);

            if (shape.strokeWidth <= 0.0) {
                insideInner = insideOuter;
            }

            return shape.fill * min(insideInner, insideOuter) + shape.stroke * max(insideOuter - insideInner, 0.0);
        }

        // Every non-fire shape: picks how to draw it from its settings, then Prism recolors it.
        fragment float4 shapeFragment(ShapeVertex in [[stage_in]],
                                      constant ShapeDraw *shapes [[buffer(0)]]) {
            ShapeDraw shape = shapes[in.index];
            float distance = length(in.pixel - shape.center);
            float4 color;

            if (length(shape.center - shape.tail) > 0.001) {
                color = lineColor(shape, in.pixel);
            } else if (shape.radiant > 0.0) {
                color = radiantColor(shape, in.pixel);
            } else if (shape.bloom > 0.0) {
                color = litRingColor(shape, in.pixel, distance);
            } else if (shape.softness > 1.0 || shape.innerSoftness > 0.0) {
                color = softColor(shape, distance);
            } else {
                color = flatColor(shape, distance);
            }

            if (shape.prism > 0.0 && color.a > 0.0) {
                color = prismColor(shape, in.pixel, color);
            }

            return color;
        }
        """
}
