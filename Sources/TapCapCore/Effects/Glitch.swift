//
//  Glitch.swift
//  TapCap
//
//  Created on 12/16/26.
//

/// The Glitch effect: around the touch, slices of the screen jump sideways and its colors split,
/// flickering for a moment. As the finger lands on a tap or long press, where it lifts from a
/// swipe, and as a dot opens into a ring.
public struct Glitch: Distortion {
    public var enabled: Bool = false

    /// The glitching area's width, as a multiple of the touch size (it's half as tall).
    public var size: Double = 2

    /// Seconds it lasts.
    public var length: Double = 0.4

    /// How far slices jump, as a fraction of the area's width.
    public var shift: Double = 0.25

    /// How far colors split, as a fraction of the touch size.
    public var split: Double = 0.06

    public init() {
    }
}

/// One glitch for the GPU. Matches `GlitchDraw` in its shader (40 bytes).
struct GlitchDraw: Equatable {
    var center: SIMD2<Float>

    /// Half the band's width (it's half as tall).
    var radius: Float
    var opacity: Float

    /// How strong (0 to 1), which flicker step it's on, how far slices jump and colors split
    /// (pixels), and the slices' height (pixels).
    var strength: Float
    var step: Float
    var shift: Float
    var split: Float
    var sliceHeight: Float
    var padding: Float = 0
}

extension Glitch {
    public static let effect = Effect.glitch
    public static let title = "Glitch"
    public static let styles: Set<IndicatorKind> = [.ring, .disc]

    public static var settingsPath: WritableKeyPath<EffectSettings, Glitch> {
        return \.glitch
    }

    public static var controls: [SettingControl] {
        return [
            .number(id: "glitch.size", title: "Area width", \.effects.glitch.size, range: 0.5...4, unit: "×"),
            .number(id: "glitch.length", title: "Duration", \.effects.glitch.length, range: 0.1...1.5, unit: "s"),
            .number(id: "glitch.shift", title: "Slice jump", \.effects.glitch.shift, range: 0...0.6),
            .number(id: "glitch.split", title: "Color split", \.effects.glitch.split, range: 0...0.2)
        ]
    }

    public static let shaderSource = """
        struct GlitchDraw {
            float2 center;
            float radius;
            float opacity;
            float strength;
            float step;
            float shift;
            float split;
            float sliceHeight;
            float padding;
        };

        // In a band around the touch twice as wide as it is tall, some horizontal slices jump
        // sideways and the colors split, all changing every flicker step.
        static float4 glitchColor(GlitchDraw glitch, float2 pixel, texture2d<float> footage) {
            float2 offset = pixel - glitch.center;
            float halfWidth = glitch.radius;
            float halfHeight = glitch.radius * 0.5;

            if (abs(offset.x) > halfWidth || abs(offset.y) > halfHeight) {
                return float4(0.0);
            }

            float slice = floor(pixel.y / max(glitch.sliceHeight, 1.0));
            float jumps = lensHash(slice, glitch.step) > 0.6 ? 1.0 : 0.0;
            float shift = (lensHash(slice, glitch.step + 17.0) - 0.5) * 2.0 * glitch.shift * jumps * glitch.strength;
            float split = glitch.split * glitch.strength;
            float3 color;
            color.r = footageAt(footage, pixel + float2(shift + split, 0.0)).r;
            color.g = footageAt(footage, pixel + float2(shift, 0.0)).g;
            color.b = footageAt(footage, pixel + float2(shift - split, 0.0)).b;
            float edges = (1.0 - smoothstep(0.85, 1.0, abs(offset.x) / halfWidth)) * (1.0 - smoothstep(0.7, 1.0, abs(offset.y) / halfHeight));
            float alpha = edges * glitch.opacity;
            return float4(saturate(color) * alpha, alpha);
        }

        vertex ShapeVertex glitchVertex(uint vertexID [[vertex_id]],
                                         uint instanceID [[instance_id]],
                                         constant GlitchDraw *draws [[buffer(0)]],
                                         constant float2 &viewport [[buffer(1)]]) {
            return lensCorner(draws[instanceID].center, draws[instanceID].radius, vertexID, instanceID, viewport);
        }

        fragment float4 glitchFragment(ShapeVertex in [[stage_in]],
                                       constant GlitchDraw *draws [[buffer(0)]],
                                       texture2d<float> footage [[texture(0)]]) {
            return glitchColor(draws[in.index], in.pixel, footage);
        }
        """

    public func endTime(of touch: Touch, in composer: TouchComposer) -> Double? {
        return composer.indicator.impactTime(of: touch, in: composer) + self.length
    }

    // It flickers 20 times a second: each step picks new slices, and some steps go quiet.
    public func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        let start = moment.impactTime
        let progress = (moment.age - start) / max(self.length, 0.05)

        if progress <= 0 || progress >= 1 {
            return
        }

        let touchSize = moment.style.touchSize
        let step = Int((moment.age - start) * 20)
        let quiet = Motion.random(seed: moment.touch.start, index: step, salt: 30) < 0.25
        let width = touchSize * self.size
        frame.add(distortion: Self.effect, draw: GlitchDraw(center: Motion.simdPoint(from: moment.position(at: start)), radius: Float(width / 2), opacity: 1,
                                                            strength: Float((1 - progress) * (quiet ? 0.15 : 1)), step: Float(step),
                                                            shift: Float(width * self.shift), split: Float(touchSize * self.split),
                                                            sliceHeight: Float(touchSize * 0.08)))
    }
}
