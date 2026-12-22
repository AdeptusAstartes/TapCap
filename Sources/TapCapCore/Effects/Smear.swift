//
//  Smear.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// The Smear effect, for swipes: the app is dragged along behind the finger like wet paint,
/// then settles back after it lifts.
public struct Smear: Distortion {
    public var enabled: Bool = false

    /// How far the app is dragged, as a fraction of the touch size.
    public var amount: Double = 0.4

    /// How wide the smeared band is, as a fraction of the touch size.
    public var width: Double = 0.6

    /// Seconds of the finger's path that are smeared, and how long it takes to settle back.
    public var length: Double = 0.25
    public var settle: Double = 0.35

    public init() {
    }
}

/// One smear for the GPU. Matches `SmearDraw` in its shader (40 bytes).
struct SmearDraw: Equatable {

    /// Between the finger and where the smeared path starts.
    var center: SIMD2<Float>
    var radius: Float
    var opacity: Float

    /// The finger, and where the smeared path starts.
    var head: SIMD2<Float>
    var tail: SIMD2<Float>

    /// How far it drags, and the band's width (pixels).
    var amount: Float
    var width: Float
}

extension Smear {
    public static let effect = Effect.smear
    public static let title = "Smear"
    public static let styles: Set<IndicatorKind> = [.ring, .disc]
    public static let note: String? = "swipes and drags only"

    public static var settingsPath: WritableKeyPath<EffectSettings, Smear> {
        return \.smear
    }

    public static var controls: [SettingControl] {
        return [
            .number(id: "smear.amount", title: "Drag distance", \.effects.smear.amount, range: 0...1.5),
            .number(id: "smear.width", title: "Smear width", \.effects.smear.width, range: 0.1...1.5),
            .number(id: "smear.length", title: "Smear length", \.effects.smear.length, range: 0.05...0.8, unit: "s"),
            .number(id: "smear.settle", title: "Settle time", \.effects.smear.settle, range: 0.05...1.5, unit: "s")
        ]
    }

    public static let shaderSource = """
        struct SmearDraw {
            float2 center;
            float radius;
            float opacity;
            float2 head;
            float2 tail;
            float amount;
            float width;
        };

        // Along the finger's recent path, the app is dragged toward the finger like wet paint,
        // hardest at the finger and across the middle of the band.
        static float4 smearColor(SmearDraw smear, float2 pixel, texture2d<float> footage) {
            float2 span = smear.head - smear.tail;
            float spanLength = max(length(span), 0.001);
            float along = clamp(dot(pixel - smear.tail, span) / (spanLength * spanLength), 0.0, 1.0);
            float across = length(pixel - (smear.tail + span * along)) / max(smear.width * 0.5, 1.0);
            float weight = exp(-across * across * 2.0) * pow(along, 0.6);
            float3 color = footageAt(footage, pixel - span / spanLength * smear.amount * weight);
            float alpha = saturate(weight * 3.0) * smear.opacity;
            return float4(saturate(color) * alpha, alpha);
        }

        vertex ShapeVertex smearVertex(uint vertexID [[vertex_id]],
                                         uint instanceID [[instance_id]],
                                         constant SmearDraw *draws [[buffer(0)]],
                                         constant float2 &viewport [[buffer(1)]]) {
            return lensCorner(draws[instanceID].center, draws[instanceID].radius, vertexID, instanceID, viewport);
        }

        fragment float4 smearFragment(ShapeVertex in [[stage_in]],
                                       constant SmearDraw *draws [[buffer(0)]],
                                       texture2d<float> footage [[texture(0)]]) {
            return smearColor(draws[in.index], in.pixel, footage);
        }
        """

    public func endTime(of touch: Touch, in composer: TouchComposer) -> Double? {
        if touch.kind != .swipe {
            return nil
        }

        return composer.travelTime(of: touch) + self.settle
    }

    // Along the last stretch of a swipe's path, dragging the app toward the finger. After the
    // finger lifts, the drag eases off.
    public func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        if moment.touch.kind != .swipe {
            return
        }

        let travel = moment.composer.travelTime(of: moment.touch)
        let settling = Motion.clamp(value: (moment.age - travel) / max(self.settle, 0.05))

        if settling >= 1 {
            return
        }

        let headTime = min(moment.age, travel)
        let head = moment.position(at: headTime)
        let tail = moment.position(at: max(headTime - self.length, 0))
        let width = moment.style.touchSize * self.width
        let span = hypot(head.x - tail.x, head.y - tail.y)

        if span < 1 {
            return
        }

        frame.add(distortion: Self.effect, draw: SmearDraw(center: SIMD2<Float>(Float((head.x + tail.x) / 2), Float((head.y + tail.y) / 2)),
                                                           radius: Float(span / 2 + width * 1.5), opacity: 1,
                                                           head: Motion.simdPoint(from: head), tail: Motion.simdPoint(from: tail),
                                                           amount: Float(moment.style.touchSize * self.amount * (1 - Motion.easeOut(value: settling))),
                                                           width: Float(width)))
    }
}
