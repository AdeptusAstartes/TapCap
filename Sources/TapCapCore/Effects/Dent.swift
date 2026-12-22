//
//  Dent.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// The Dent effect: the screen sinks under the finger like a rubber sheet, drawing the app in
/// toward the touch and shading the hollow, then springs back with a wobble as it lifts. It
/// follows the finger.
public struct Dent: Distortion {
    public var enabled: Bool = false

    /// The dent's size, as a multiple of the touch size.
    public var size: Double = 1.6

    /// How deep it sinks (0 is flat, 1 is a lot).
    public var depth: Double = 0.4

    /// How much it wobbles springing back (0 settles at once, 1 rings on).
    public var wobble: Double = 0.45

    /// Shade in the hollow and light on its rim (0 is none).
    public var shade: Double = 0.5

    public init() {
    }
}

/// One dent for the GPU. Matches `DentDraw` in its shader (24 bytes).
struct DentDraw: Equatable {
    var center: SIMD2<Float>
    var radius: Float
    var opacity: Float

    /// How deep (negative bulges, as it springs back), and the shade in the hollow.
    var depth: Float
    var shade: Float
}

extension Dent {
    public static let effect = Effect.dent
    public static let title = "Dent"
    public static let styles: Set<IndicatorKind> = [.ring, .disc]

    /// Seconds it takes to press in, and to spring back after the finger lifts.
    static let pressTime = 0.12
    static let settleTime = 0.6

    public static var settingsPath: WritableKeyPath<EffectSettings, Dent> {
        return \.dent
    }

    public static var controls: [SettingControl] {
        return [
            .slider(id: "dent.size", title: "Dent size", \.effects.dent.size, range: 0.5...3, unit: "×"),
            .slider(id: "dent.depth", title: "Depth", \.effects.dent.depth, range: 0...1),
            .slider(id: "dent.wobble", title: "Wobble", \.effects.dent.wobble, range: 0...0.9),
            .slider(id: "dent.shade", title: "Shading", \.effects.dent.shade, range: 0...1)
        ]
    }

    public static let shaderSource = """
        struct DentDraw {
            float2 center;
            float radius;
            float opacity;
            float depth;
            float shade;
        };

        // The app is drawn in toward the middle (a negative depth bulges it out, as it springs
        // back), the hollow is shaded, and its far rim catches the light.
        static float4 dentColor(DentDraw dent, float2 pixel, texture2d<float> footage) {
            float2 offset = pixel - dent.center;
            float r = length(offset) / max(dent.radius, 1.0);

            if (r >= 1.0) {
                return float4(0.0);
            }

            float profile = (1.0 - r * r) * (1.0 - r * r);
            float3 color = footageAt(footage, dent.center + offset * (1.0 + dent.depth * profile));
            float2 outward = r > 0.0001 ? normalize(offset) : float2(0.0);
            float slope = 4.0 * r * (1.0 - r * r);
            float facing = dot(outward, normalize(float2(1.0, 1.0)));
            color *= 1.0 - dent.depth * profile * dent.shade * 0.6;
            color += dent.depth * slope * facing * dent.shade * 0.25;
            float alpha = (1.0 - smoothstep(0.9, 1.0, r)) * dent.opacity;
            return float4(saturate(color) * alpha, alpha);
        }

        vertex ShapeVertex dentVertex(uint vertexID [[vertex_id]],
                                         uint instanceID [[instance_id]],
                                         constant DentDraw *draws [[buffer(0)]],
                                         constant float2 &viewport [[buffer(1)]]) {
            return lensCorner(draws[instanceID].center, draws[instanceID].radius, vertexID, instanceID, viewport);
        }

        fragment float4 dentFragment(ShapeVertex in [[stage_in]],
                                       constant DentDraw *draws [[buffer(0)]],
                                       texture2d<float> footage [[texture(0)]]) {
            return dentColor(draws[in.index], in.pixel, footage);
        }
        """

    public func endTime(of touch: Touch, in composer: TouchComposer) -> Double? {
        return composer.liftTime(of: touch) + Self.settleTime
    }

    // Presses in as the finger lands, holds while it's down, and springs back with a wobble as it
    // lifts (overshooting into a bulge). It follows the finger.
    public func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        let depth: Double

        if moment.age < moment.lift {
            depth = self.depth * Motion.easeOut(value: moment.age / Self.pressTime)
        } else {
            let since = moment.age - moment.lift

            if since >= Self.settleTime {
                return
            }

            // A damped spring: each quarter-second swing is `wobble` times the last.
            let period = 0.25
            let damping = -log(max(self.wobble, 0.01)) / period
            let pressed = self.depth * Motion.easeOut(value: moment.lift / Self.pressTime)
            depth = pressed * exp(-damping * since) * cos(2 * Double.pi * since / period)
        }

        frame.add(distortion: Self.effect, draw: DentDraw(center: Motion.simdPoint(from: moment.here), radius: Float(moment.style.touchSize * self.size / 2),
                                                          opacity: 1, depth: Float(depth), shade: Float(self.shade)))
    }
}
