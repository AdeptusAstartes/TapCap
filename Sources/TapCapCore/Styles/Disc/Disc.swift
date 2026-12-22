//
//  Disc.swift
//  TapCap
//
//  Created on 12/22/26.
//

/// Disc's own settings, saved under "style.disc".
public struct DiscSettings: Equatable, Codable, Sendable {

    /// How gradually its edge fades, as a fraction of the touch size (0 is crisp).
    public var softness: Double = 0

    public init() {
    }
}

/// A solid shape with no outline, from a crisp disc to a soft glow.
public enum Disc: Indicator {
    public static let kind = IndicatorKind.disc
    public static let title = "Disc"

    // MARK: - Presets
    public static var tuned: TouchStyle {
        return DiscSubtlePreset().style
    }

    public static var presets: [any StylePreset] {
        return [DiscSubtlePreset(), DiscSoftPreset(), DiscSpotlightPreset()]
    }

    // MARK: - Drawing
    public static func draw(moment: TouchMoment, into frame: inout TouchFrame) {
        if moment.opacity <= 0.01 {
            return
        }

        // The fade is centered on the touch's edge, so softening it doesn't change its size.
        let style = moment.style
        let size = style.touchSize * moment.scale
        let fade = size * style.disc.softness
        frame.shapes.append(ShapeDraw(center: Motion.simdPoint(from: moment.here), outerRadius: Float((size + fade) / 2), strokeWidth: 0,
                                      fill: moment.paint.premultiplied(opacity: style.fillOpacity * moment.opacity), stroke: .zero,
                                      softness: Float(fade)))
    }
}
