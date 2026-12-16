//
//  TunedStyles.swift
//  Adept
//
//  Created on 12/15/26.
//

/// The styles Adept offers. A style is a shape plus the settings tuned to make it look right;
/// the shape can't be changed on its own. Picking a style loads these values, to tweak from there.
extension TouchStyle {

    public static func tuned(kind: IndicatorKind) -> TouchStyle {
        var style = TouchStyle()
        style.indicator = kind

        switch kind {
        case .ring:

            // The Python prototype's look, which is also TouchStyle's defaults.
            break

        case .halo:

            // Diffuse: a faint band of light that blooms out slowly and dims, with no hard edge.
            style.touchSize = 150
            style.fillOpacity = 0.06
            style.outlineOpacity = 0.4
            style.timing.popIn = 0.2
            style.timing.startScale = 0.7
            style.timing.fadeOut = 0.45
            style.timing.swell = 0.25
            style.ripple.enabled = false
            style.trail.kind = .line
            style.trail.opacity = 0.18
            style.trail.width = 0.5
            style.trail.length = 0.25

        case .sonar:

            // An echo: thin rings traveling out and fading slowly, with nothing at the center.
            style.touchSize = 110
            style.outlineOpacity = 0.75
            style.outlineWidth = 0.02
            style.ripple.enabled = false
            style.settings.sonarRings = 4
            style.settings.sonarInterval = 0.1
            style.settings.sonarGrowth = 3.2
            style.settings.sonarLength = 0.8
            style.trail.kind = .dots
            style.trail.count = 5
            style.trail.width = 0.25

        case .ringBurst:

            // Like Cardhop's App Store preview: opaque, and the burst is the whole effect.
            style.touchSize = 120
            style.outlineOpacity = 1
            style.ripple.enabled = false
            style.trail.kind = .line
            style.trail.opacity = 0.6
            style.trail.length = 0.18

        case .fire:

            // A ring of fire, in its own colors; nothing else is drawn.
            style.touchSize = 120
            style.glowOpacity = 0
            style.ripple.enabled = false
            style.trail.kind = .none
        }

        return style
    }
}

/// A named look within a style: every setting except color and size, which stay as the person
/// set them when a preset is picked.
public struct StylePreset: Equatable, Identifiable, Sendable {
    public var name: String
    public var style: TouchStyle

    public var id: String {
        return "\(self.style.indicator.rawValue).\(self.name)"
    }

    /// The preset's look with this color and touch size.
    public func applied(color: String, touchSize: Double) -> TouchStyle {
        var style = self.style
        style.color = color
        style.touchSize = touchSize
        return style
    }

    /// Whether a style is this preset, whatever its color and size.
    public func matches(style: TouchStyle) -> Bool {
        return self.applied(color: style.color, touchSize: style.touchSize) == style
    }
}

extension TouchStyle {

    /// The presets for a style. The first is the style's default (`tuned(kind:)`).
    public static func presets(kind: IndicatorKind) -> [StylePreset] {
        let base = TouchStyle.tuned(kind: kind)

        switch kind {
        case .ring:
            // Barely there: a faint fill, a thin outline and a quick, small pop.
            var subtle = base
            subtle.fillOpacity = 0.18
            subtle.outlineOpacity = 0.7
            subtle.outlineWidth = 0.03
            subtle.timing.popIn = 0.06
            subtle.timing.startScale = 0.8
            subtle.timing.swell = 0.05
            subtle.ripple.enabled = false
            subtle.trail.opacity = 0.15

            // Loud: a heavy fill and outline, a big glow, a bigger ripple, and a springy press.
            var bold = base
            bold.fillOpacity = 0.6
            bold.outlineOpacity = 1
            bold.outlineWidth = 0.09
            bold.glowOpacity = 0.6
            bold.glowSize = 1.9
            bold.timing.spring = true
            bold.timing.springBounce = 0.6
            bold.ripple.opacity = 1
            bold.ripple.width = 0.06
            bold.ripple.growth = 2.8
            bold.trail.opacity = 0.5

            // A crisp outline with nothing inside, and a line trail.
            var outline = base
            outline.fillOpacity = 0
            outline.outlineOpacity = 1
            outline.outlineWidth = 0.06
            outline.trail.kind = .line
            outline.trail.opacity = 0.45
            outline.trail.width = 0.2

            return [
                StylePreset(name: "Filled", style: base),
                StylePreset(name: "Subtle", style: subtle),
                StylePreset(name: "Bold", style: bold),
                StylePreset(name: "Outline", style: outline)
            ]

        case .halo:
            var spotlight = base
            spotlight.fillOpacity = 0.35
            spotlight.outlineOpacity = 0.5
            spotlight.settings.haloWidth = 0.35
            spotlight.settings.haloSoftness = 0.45

            var neon = base
            neon.fillOpacity = 0
            neon.outlineOpacity = 0.9
            neon.glowOpacity = 0.4
            neon.settings.haloWidth = 0.1
            neon.settings.haloSoftness = 0.15
            neon.trail.opacity = 0.35

            return [
                StylePreset(name: "Soft", style: base),
                StylePreset(name: "Spotlight", style: spotlight),
                StylePreset(name: "Neon", style: neon)
            ]

        case .sonar:
            var radar = base
            radar.outlineOpacity = 0.6
            radar.settings.sonarRings = 6
            radar.settings.sonarInterval = 0.07
            radar.settings.sonarGrowth = 4
            radar.settings.sonarLength = 1

            var echo = base
            echo.outlineWidth = 0.045
            echo.outlineOpacity = 0.95
            echo.settings.sonarRings = 2
            echo.settings.sonarInterval = 0.18
            echo.settings.sonarGrowth = 2.4

            return [
                StylePreset(name: "Ping", style: base),
                StylePreset(name: "Radar", style: radar),
                StylePreset(name: "Echo", style: echo)
            ]

        case .ringBurst:
            var shockwave = base
            shockwave.settings.burstEnd = 2.2
            shockwave.settings.burstLength = 0.6
            shockwave.settings.burstHoleSpeed = 2

            var snap = base
            snap.settings.burstEnd = 1.2
            snap.settings.burstLength = 0.3
            snap.settings.burstHoleSpeed = 4

            return [
                StylePreset(name: "Pop", style: base),
                StylePreset(name: "Shockwave", style: shockwave),
                StylePreset(name: "Snap", style: snap)
            ]

        case .fire:

            // One front runs once around the ring.
            var trace = base
            trace.settings.fireMode = .trace
            trace.settings.fireTravel = 0.5

            // The whole ring catches at once, with taller flames.
            var blaze = base
            blaze.settings.fireMode = .blaze
            blaze.settings.fireReach = 0.75

            return [
                StylePreset(name: "Collide", style: base),
                StylePreset(name: "Trace", style: trace),
                StylePreset(name: "Blaze", style: blaze)
            ]
        }
    }

    /// The preset this style is (ignoring color and size), or nil if it's been customized.
    public var preset: StylePreset? {
        return Self.presets(kind: self.indicator).first { preset in
            return preset.matches(style: self)
        }
    }
}

extension IndicatorKind {

    /// The style's name.
    public var title: String {
        switch self {
        case .ring:
            return "Ring"

        case .halo:
            return "Halo"

        case .sonar:
            return "Sonar"

        case .ringBurst:
            return "Ring Burst"

        case .fire:
            return "Fire"
        }
    }
}

extension TrailKind {
    public var title: String {
        switch self {
        case .none:
            return "None"

        case .ghosts:
            return "Ghosts"

        case .line:
            return "Line"

        case .dots:
            return "Dots"
        }
    }
}
