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
            float core;
            float bloom;
            float bloomOpacity;
            float radiant;
            float falloff;
            float shimmer;
            float time;
            float padding[3];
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

        // Lit drawing. `across` is how far from a line's middle a pixel is, as a share of half its
        // width (0 in the middle, 1 at its edge); the middle runs white-hot.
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

        // Premultiplied `top` over `bottom`.
        static float4 over(float4 top, float4 bottom) {
            return top + bottom * (1.0 - top.a);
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
                float4 color = shape.fill * mix(shape.tailOpacity, 1.0, along);

                if (shape.bloom > 0.0) {
                    float4 glow = color * shape.bloomOpacity * bloomFalloff(max(distance - radius, 0.0), shape.bloom);
                    return over(litLine(color, distance / max(radius, 0.5), shape.core) * coverage, glow);
                }

                return color * coverage;
            }

            float distance = length(in.pixel - shape.center);

            // Radiant light: falls off like light from a source (an inverse square, eased to zero
            // at the edge), white-hot in the middle, with a slow shimmer turning around it.
            if (shape.radiant > 0.0) {
                float r = distance / max(shape.outerRadius, 1.0);

                if (r >= 1.0) {
                    return float4(0.0);
                }

                float a = shape.falloff;
                float edge = 1.0 / (1.0 + a * a);
                float light = (1.0 / (1.0 + (r * a) * (r * a)) - edge) / (1.0 - edge);
                float2 offset = in.pixel - shape.center;
                float angle = atan2(offset.y, offset.x);
                float wave = sin(angle * 5.0 + shape.time * 3.0) * sin(angle * 3.0 - shape.time * 2.3 + r * 6.0);
                light *= 1.0 - shape.shimmer * 0.5 * (1.0 - wave) * smoothstep(0.0, 0.3, r);
                float heat = shape.radiant * exp(-r * r * 10.0);
                float4 color = shape.fill;
                return float4(mix(color.rgb, float3(color.a), heat), color.a) * light;
            }

            // A lit ring: the outline is a tube of light that blooms both ways, over the fill.
            if (shape.bloom > 0.0) {
                float halfWidth = max(shape.strokeWidth * 0.5, 0.5);
                float middle = shape.outerRadius - halfWidth;
                float fromMiddle = abs(distance - middle);
                float tube = clamp(halfWidth - fromMiddle + 0.5, 0.0, 1.0);
                float4 lit = litLine(shape.stroke, fromMiddle / halfWidth, shape.core) * tube;
                float4 glow = shape.stroke * shape.bloomOpacity * bloomFalloff(max(fromMiddle - halfWidth, 0.0), shape.bloom);
                float4 inside = shape.fill * clamp(middle - distance + 0.5, 0.0, 1.0);
                return over(lit, over(glow, inside));
            }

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

        // MARK: Fire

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

        // Cheap pseudo-random value in 0...1 for a grid cell. An integer hash, not the usual
        // fract(sin(...)): at video-pixel coordinates sin's argument gets large enough to lose
        // precision on the GPU, which shows up as stripes.
        static float fireHash(float2 p) {
            uint2 q = uint2(int2(p)) * uint2(1597334673u, 3812015801u);
            uint n = (q.x ^ q.y) * 1597334673u;
            return float(n) * (1.0 / 4294967295.0);
        }

        // Smooth value noise: random values at grid corners, blended with a smoothstep curve.
        static float fireNoise(float2 p) {
            float2 cell = floor(p);
            float2 f = fract(p);
            float2 u = f * f * (3.0 - 2.0 * f);
            float bottom = mix(fireHash(cell), fireHash(cell + float2(1, 0)), u.x);
            float top = mix(fireHash(cell + float2(0, 1)), fireHash(cell + float2(1, 1)), u.x);
            return mix(bottom, top, u.y);
        }

        // Fractal noise: 5 layers, each twice as detailed and half as strong as the last, for
        // the turbulent, self-similar texture flames have.
        static float fireFBM(float2 p) {
            float value = 0.0;
            float amplitude = 0.5;

            for (int i = 0; i < 5; i++) {
                value += amplitude * fireNoise(p);
                p = p * 2.02 + float2(1.7, 9.2);
                amplitude *= 0.5;
            }

            return value;
        }

        // The flame texture. The lookup is offset by two more scrolling noise fields (domain
        // warp), which makes the flames lick and curl instead of just sliding upward.
        static float fireField(float2 p, float time) {
            float2 warp = float2(fireFBM(p + float2(0.0, -time * 1.1)), fireFBM(p + float2(5.2, -time * 1.4)));
            return fireFBM(p + warp * 1.6 + float2(0.0, -time * 2.2));
        }

        // Flame value (0...1) to a color: deep red at the cool edges, through orange, to a pale
        // yellow core. Not premultiplied.
        static float3 fireColor(float flame) {
            float3 color = mix(float3(0.45, 0.02, 0.0), float3(0.9, 0.12, 0.0), smoothstep(0.0, 0.25, flame));
            color = mix(color, float3(1.0, 0.5, 0.05), smoothstep(0.25, 0.55, flame));
            return mix(color, float3(1.0, 0.92, 0.6), smoothstep(0.55, 0.95, flame));
        }

        vertex ShapeVertex fireVertex(uint vertexID [[vertex_id]],
                                      uint instanceID [[instance_id]],
                                      constant FireDraw *fires [[buffer(0)]],
                                      constant float2 &viewport [[buffer(1)]]) {
            FireDraw fire = fires[instanceID];

            // Room for the flames at their tallest, and the flare above the ring.
            float extent = fire.radius * 2.6 + fire.reach * 2.2 + 2.0;
            float2 low = fire.center - extent;
            float2 high = fire.center + extent;
            float2 pixel = float2((vertexID & 1) ? high.x : low.x, (vertexID & 2) ? high.y : low.y);

            ShapeVertex out;
            out.position = float4(pixel.x / viewport.x * 2.0 - 1.0, 1.0 - pixel.y / viewport.y * 2.0, 0.0, 1.0);
            out.pixel = pixel;
            out.index = instanceID;
            return out;
        }

        // A ring of fire: flames burning along a circle. Fire fronts travel the ring (two racing up
        // the sides from the bottom, one running once around, or the whole ring at once), and
        // everything they've passed keeps burning, then dies down to a smolder until the burnout.
        // Flames lick outward from the ring, longer off the top than the bottom; in collide mode
        // they flare upward where the two fronts meet. Sizes scale with the ring's radius.
        fragment float4 fireFragment(ShapeVertex in [[stage_in]],
                                     constant FireDraw *fires [[buffer(0)]]) {

            // Look of the flames
            const float churnSpeed = 3.0;       // how fast the flames rise and churn
            const float flameBody = 1.6;        // higher = fuller flames
            const float heightFalloff = 1.4;    // higher = flames die out closer to the ring
            const float coreHeat = 1.8;         // color only: higher = more orange and yellow core
            const float opacityRamp = 0.1;      // flame value at which flames turn fully opaque

            // Shape around the ring: the band straddles it
            const float innerReach = 0.7;       // reach inward, as a fraction of the outward reach
            const float bottomReach = 0.8;      // the bottom's outward reach, as a fraction of the top's
            const float growth = 1.0;           // collide: flames grow up to (1 + growth)x as the fronts near the top
            const float headTaper = 0.7;        // radii behind a front over which the band tapers to a rounded tip

            // Behavior over time
            const float trailFade = 0.8;        // trail's die-down time, as a fraction of the travel time...
            const float trailFadeGrowth = 2.0;  // ...stretched up to (1 + this)x along the run
            const float igniteTime = 0.05;      // seconds for each point of the ring to catch
            const float coolDown = 0.35;        // heat below which flames weaken as well as shrink
            const float smolder = 0.35;         // heat the ring keeps once lit, until the burnout

            // Collide's flare where the fronts meet
            const float flareReach = 1.4;       // radii the flare reaches above the ring at its peak
            const float flareSpread = 0.5;      // radii to each side over which it tapers off
            const float flareBleed = 0.12;      // radii it bleeds down over the ring
            const float flarePeak = 0.15;       // seconds after the fronts meet for it to peak
            const float flareDecay = 0.35;      // seconds after the peak to die down to ~37%

            FireDraw fire = fires[in.index];
            float radius = fire.radius;
            float travel = max(fire.travel, 0.001);
            float time = fire.age;
            bool collide = fire.mode < 0.5;
            bool blaze = fire.mode > 1.5;

            // Position relative to the center (y down). For the nearest point on the ring: d is
            // the signed distance (outside positive), s how far along the half circle it is from
            // the bottom (the ring is mirror-symmetric, so |x| covers both halves), and upness how
            // much the ring faces up there (1 at the top, 0 at the bottom).
            float2 q = in.pixel - fire.center;
            float halfPerimeter = M_PI_F * radius;
            float angle = atan2(abs(q.x), q.y);
            float s = radius * angle;
            float d = length(q) - radius;
            float upness = angle / M_PI_F;

            // Where this point sits along the fronts' run, in pixels.
            float runPosition;
            float runLength;

            if (collide) {
                runPosition = s;
                runLength = halfPerimeter;
            } else if (blaze) {
                runPosition = 0.0;
                runLength = halfPerimeter;
            } else {
                runPosition = q.x <= 0.0 ? s : 2.0 * halfPerimeter - s;  // left half first, then back down the right
                runLength = 2.0 * halfPerimeter;
            }

            // Trace starts AND ends at the bottom, so a point just either side of it belongs to
            // both ends of the run. Evaluate both and keep the stronger flame, so the rounded
            // ends overlap instead of leaving a gap.
            float taper = headTaper * radius;
            float otherRunPosition = runPosition;

            if (!collide && !blaze && q.y >= 0.0 && abs(q.x) < taper) {
                otherRunPosition = q.x <= 0.0 ? runPosition + runLength : runPosition - runLength;
            }

            float allOut = 1.0 - smoothstep(fire.burnStart, fire.burnStart + max(fire.burnout, 0.001), time);
            float n = fireField(in.pixel / fire.textureSize, fire.time * churnSpeed);
            float flame = 0.0;
            float endOverlap = taper * 0.5;

            for (int candidate = 0; candidate < 2; candidate++) {
                float candidatePosition = candidate == 0 ? runPosition : otherRunPosition;
                float along = clamp(candidatePosition / runLength, 0.0, 1.0);
                float sinceLit = time - candidatePosition / runLength * travel;

                if (sinceLit <= 0.0) {
                    continue;
                }

                // Taper the band to a rounded tip behind a moving front, and round off both ends
                // of the run. The whole ring catching at once has neither.
                float tip = 1.0;

                if (!blaze) {
                    float behindFront = sinceLit * runLength / travel;
                    tip = sqrt(smoothstep(0.0, taper, behindFront));
                    tip *= sqrt(smoothstep(-endOverlap, taper - endOverlap, candidatePosition));
                    tip *= sqrt(smoothstep(-endOverlap, taper - endOverlap, runLength - candidatePosition));
                }

                // Catches as the front arrives, then dies down to a smolder. The band's reach on
                // both sides shrinks with heat, so a cooled section burns out completely instead
                // of leaving a glowing line on the ring.
                float fade = travel * trailFade * (1.0 + trailFadeGrowth * along);
                float heat = smoothstep(0.0, igniteTime, sinceLit) * max(exp(-sinceLit / fade), smolder) * allOut;
                float grow = collide ? 1.0 + growth * along : 1.0;
                float outward = max(fire.reach * mix(bottomReach, 1.0, upness) * heat * grow * tip, 0.001);
                float inward = max(fire.reach * innerReach * heat * grow * tip, 0.001);
                float beyond = max(d, 0.0) / outward + max(-d, 0.0) / inward;
                flame = max(flame, n * flameBody * smoothstep(0.0, coolDown, heat) - beyond * heightFalloff);
            }

            // Collide's flare: flames erupting upward from the top where the fronts meet, tallest
            // in the middle, then shrinking back into the ring.
            float sinceMeet = time - travel;

            if (collide && sinceMeet > 0.0) {
                float buildUp = smoothstep(0.0, flarePeak, sinceMeet);
                float flareHeat = buildUp * exp(-max(sinceMeet - flarePeak, 0.0) / flareDecay) * allOut;
                float spread = flareSpread * radius;
                float bell = exp(-(q.x * q.x) / (spread * spread));
                float reach = max(flareReach * radius * flareHeat * bell, 0.001);
                float aboveEdge = -(q.y + radius);
                float bleed = max(flareBleed * radius * flareHeat * bell, 0.001);
                float beyond = max(aboveEdge, 0.0) / reach + max(-aboveEdge, 0.0) / bleed;
                flame = max(flame, n * flameBody * smoothstep(0.0, coolDown, flareHeat * bell) - beyond * heightFalloff);
            }

            flame = clamp(flame, 0.0, 1.0);

            if (flame <= 0.0) {
                return float4(0.0);
            }

            // Color from a hotter copy of the flame value, shape (alpha) from the real one.
            float alpha = smoothstep(0.0, opacityRamp, flame);
            return float4(fireColor(min(flame * coreHeat, 1.0)) * alpha, alpha);
        }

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

        vertex ShapeVertex fireTrailVertex(uint vertexID [[vertex_id]],
                                           uint instanceID [[instance_id]],
                                           constant FireTrailDraw *trails [[buffer(0)]],
                                           constant float2 &viewport [[buffer(1)]]) {
            FireTrailDraw trail = trails[instanceID];
            float2 pixel = float2((vertexID & 1) ? trail.high.x : trail.low.x, (vertexID & 2) ? trail.high.y : trail.low.y);

            ShapeVertex out;
            out.position = float4(pixel.x / viewport.x * 2.0 - 1.0, 1.0 - pixel.y / viewport.y * 2.0, 0.0, 1.0);
            out.pixel = pixel;
            out.index = instanceID;
            return out;
        }

        // A swipe's fire trail: a band of the same flames as the ring, straddling the path and
        // reaching further upward than down, as flames do. Its reach shrinks with heat, so the
        // trail dies down behind the finger and goes out instead of leaving a glowing line. Each
        // pixel burns from the nearest point of the path, so the trail is one smooth fire.
        fragment float4 fireTrailFragment(ShapeVertex in [[stage_in]],
                                          constant FireTrailDraw *trails [[buffer(0)]],
                                          constant float4 *points [[buffer(2)]]) {

            // The ring's flames (see fireFragment), so the two read as one fire.
            const float churnSpeed = 3.0;
            const float flameBody = 1.6;
            const float heightFalloff = 1.4;
            const float coreHeat = 1.8;
            const float opacityRamp = 0.1;
            const float upward = 1.6;           // how much further the flames reach up than down

            // Below this heat the flames weaken as well as narrow, gone entirely by fadeOut, so a
            // cooled stretch goes out instead of leaving a thin bright line along the path.
            const float fadeOut = 0.12;
            const float coolDown = 0.5;

            FireTrailDraw trail = trails[in.index];
            float2 p = in.pixel;
            float n = fireField(p / trail.textureSize, trail.time * churnSpeed);
            float flame = 0.0;

            for (uint i = 0; i + 1 < trail.count; i++) {
                float4 from = points[trail.first + i];
                float4 to = points[trail.first + i + 1];
                float2 span = to.xy - from.xy;
                float spanSquared = dot(span, span);
                float along = spanSquared > 0.001 ? clamp(dot(p - from.xy, span) / spanSquared, 0.0, 1.0) : 0.0;
                float4 point = mix(from, to, along);
                float heat = point.z;

                if (heat <= 0.0) {
                    continue;
                }

                // Distance from the path, counting distance above it as less, so flames lick up.
                float2 offset = p - point.xy;
                offset.y = offset.y < 0.0 ? offset.y / upward : offset.y;
                float reach = max(trail.reach * heat, 0.001);
                flame = max(flame, n * flameBody * smoothstep(fadeOut, coolDown, heat) - length(offset) / reach * heightFalloff);
            }

            flame = clamp(flame, 0.0, 1.0);

            if (flame <= 0.0) {
                return float4(0.0);
            }

            float alpha = smoothstep(0.0, opacityRamp, flame);
            return float4(fireColor(min(flame * coreHeat, 1.0)) * alpha, alpha);
        }
        """
}
