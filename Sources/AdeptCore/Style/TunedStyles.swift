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
            style.pulse.enabled = false
            style.trail.kind = .line
            style.trail.opacity = 0.18
            style.trail.width = 0.5
            style.trail.length = 0.25

        case .sonar:

            // An echo: thin rings traveling out and fading slowly, with nothing at the center.
            style.touchSize = 110
            style.outlineOpacity = 0.75
            style.outlineWidth = 0.02
            style.pulse.enabled = false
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
            style.pulse.enabled = false
            style.trail.kind = .line
            style.trail.opacity = 0.6
            style.trail.length = 0.18

        case .fire:

            // A ring of fire, in its own colors; nothing else is drawn.
            style.touchSize = 120
            style.glowOpacity = 0
            style.pulse.enabled = false
            style.trail.kind = .none
        }

        return style
    }
}

/// A named look within a style: every setting except color, size and effects, which stay as the
/// person set them when a preset is picked. A preset also tunes each effect for its look, used
/// when that effect is on.
public struct StylePreset: Equatable, Identifiable, Sendable {
    public var name: String
    public var style: TouchStyle

    /// Each effect, tuned for this preset (`enabled` is ignored).
    public var neon = Neon()
    public var plasma = Plasma()
    public var radiant = Radiant()
    public var prism = Prism()
    public var sparks = Sparks()
    public var glint = Glint()
    public var charge = Charge()
    public var ripple = WaterRipple()
    public var glass = Glass()
    public var dent = Dent()
    public var shockwave = Shockwave()
    public var smear = Smear()
    public var glitch = Glitch()

    public var id: String {
        return "\(self.style.indicator.rawValue).\(self.name)"
    }

    public init(name: String, style: TouchStyle, neon: Neon = Neon(), radiant: Radiant = Radiant(), sparks: Sparks = Sparks(),
                glint: Glint = Glint(), charge: Charge = Charge()) {
        self.name = name
        self.style = style
        self.neon = neon
        self.radiant = radiant
        self.sparks = sparks
        self.glint = glint
        self.charge = charge
    }

    /// The preset's look, keeping another style's color, size and effects. Effects that are on
    /// get this preset's tuning.
    public func applied(keeping current: TouchStyle) -> TouchStyle {
        var style = self.style
        style.color = current.color
        style.touchSize = current.touchSize

        for effect in Effect.allCases {
            style.set(effect: effect, on: current.isOn(effect: effect), tunedBy: self)
        }

        return style
    }

    /// This preset's look with an effect turned on (with this preset's tuning for it) or off.
    public func tuned(effect: Effect, on: Bool) -> TouchStyle {
        var style = self.style
        style.set(effect: effect, on: on, tunedBy: self)
        return style
    }

    /// Whether a style is this preset, whatever its color, size and effects.
    public func matches(style: TouchStyle) -> Bool {
        var preset = self.applied(keeping: style)
        preset.neon = style.neon
        preset.plasma = style.plasma
        preset.radiant = style.radiant
        preset.prism = style.prism
        preset.sparks = style.sparks
        preset.glint = style.glint
        preset.charge = style.charge
        preset.ripple = style.ripple
        preset.glass = style.glass
        preset.dent = style.dent
        preset.shockwave = style.shockwave
        preset.smear = style.smear
        preset.glitch = style.glitch
        return preset == style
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
            subtle.pulse.enabled = false
            subtle.trail.opacity = 0.15

            // Loud: a heavy fill and outline, a big glow, a bigger pulse, and a springy press.
            var bold = base
            bold.fillOpacity = 0.6
            bold.outlineOpacity = 1
            bold.outlineWidth = 0.09
            bold.glowOpacity = 0.6
            bold.glowSize = 1.9
            bold.timing.spring = true
            bold.timing.springBounce = 0.6
            bold.pulse.opacity = 1
            bold.pulse.width = 0.06
            bold.pulse.growth = 2.8
            bold.trail.opacity = 0.5

            // A crisp outline with nothing inside, and a line trail.
            var outline = base
            outline.fillOpacity = 0
            outline.outlineOpacity = 1
            outline.outlineWidth = 0.06
            outline.trail.kind = .line
            outline.trail.opacity = 0.45
            outline.trail.width = 0.2

            // Neon for each: thin outlines get a gentler core and a shorter bloom, so they read as
            // fine wire; heavy ones a hotter core and a wider bloom.
            var filledNeon = Neon()
            filledNeon.core = 0.5
            filledNeon.bloom = 0.28

            var subtleNeon = Neon()
            subtleNeon.core = 0.4
            subtleNeon.bloom = 0.2
            subtleNeon.bloomOpacity = 0.55
            subtleNeon.flicker = 0.4

            var boldNeon = Neon()
            boldNeon.core = 0.65
            boldNeon.bloom = 0.38
            boldNeon.bloomOpacity = 0.75

            var outlineNeon = Neon()
            outlineNeon.core = 0.55
            outlineNeon.bloom = 0.3
            outlineNeon.bloomOpacity = 0.7

            // Sparks: fewer and shorter for Subtle, more and further for Bold.
            var subtleSparks = Sparks()
            subtleSparks.count = 8
            subtleSparks.reach = 0.7
            subtleSparks.life = 0.35
            subtleSparks.size = 0.025

            var boldSparks = Sparks()
            boldSparks.count = 20
            boldSparks.reach = 1.5
            boldSparks.size = 0.045

            // Glint and Charge: smaller and quicker for Subtle, bigger for Bold.
            var subtleGlint = Glint()
            subtleGlint.size = 0.6
            subtleGlint.life = 0.28

            var boldGlint = Glint()
            boldGlint.size = 1.2

            var boldCharge = Charge()
            boldCharge.flash = 2
            boldCharge.motes = 12

            return [
                StylePreset(name: "Filled", style: base, neon: filledNeon),
                StylePreset(name: "Subtle", style: subtle, neon: subtleNeon, sparks: subtleSparks, glint: subtleGlint),
                StylePreset(name: "Bold", style: bold, neon: boldNeon, sparks: boldSparks, glint: boldGlint, charge: boldCharge),
                StylePreset(name: "Outline", style: outline, neon: outlineNeon)
            ]

        case .halo:
            var spotlight = base
            spotlight.fillOpacity = 0.35
            spotlight.outlineOpacity = 0.5
            spotlight.settings.haloWidth = 0.35
            spotlight.settings.haloSoftness = 0.45

            // A thin, bright band of light with nothing inside.
            var rim = base
            rim.fillOpacity = 0
            rim.outlineOpacity = 0.9
            rim.glowOpacity = 0.4
            rim.settings.haloWidth = 0.1
            rim.settings.haloSoftness = 0.15
            rim.trail.opacity = 0.35

            // Radiant: a soft, wide light for Soft; a bright, tight one for Spotlight; a dim
            // glow with a hot pinpoint for Rim, so its band stays the star.
            var softRadiant = Radiant()
            softRadiant.core = 0.6
            softRadiant.falloff = 3
            softRadiant.opacity = 0.7

            var spotlightRadiant = Radiant()
            spotlightRadiant.core = 0.9
            spotlightRadiant.falloff = 5
            spotlightRadiant.reach = 0.9

            var rimRadiant = Radiant()
            rimRadiant.core = 1
            rimRadiant.falloff = 7
            rimRadiant.opacity = 0.6
            rimRadiant.shimmer = 0.15

            return [
                StylePreset(name: "Soft", style: base, radiant: softRadiant),
                StylePreset(name: "Spotlight", style: spotlight, radiant: spotlightRadiant),
                StylePreset(name: "Rim", style: rim, radiant: rimRadiant)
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

            // Neon: thin tubes with a wake of light behind each ring. Radar's many rings get a
            // short wake so they don't blur together; Echo's two get a long one.
            var pingNeon = Neon()
            pingNeon.core = 0.5
            pingNeon.bloom = 0.15
            pingNeon.flicker = 0
            pingNeon.wake = 0.25

            var radarNeon = pingNeon
            radarNeon.bloom = 0.12
            radarNeon.wake = 0.15

            var echoNeon = pingNeon
            echoNeon.core = 0.6
            echoNeon.bloom = 0.22
            echoNeon.wake = 0.4

            return [
                StylePreset(name: "Ping", style: base, neon: pingNeon),
                StylePreset(name: "Radar", style: radar, neon: radarNeon),
                StylePreset(name: "Echo", style: echo, neon: echoNeon)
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

            // Neon: the dot glows, and the ring it bursts into stays lit as it thins.
            var popNeon = Neon()
            popNeon.core = 0.6
            popNeon.bloom = 0.3
            popNeon.flicker = 0

            var shockwaveNeon = popNeon
            shockwaveNeon.bloom = 0.4

            var snapNeon = popNeon
            snapNeon.bloom = 0.22

            // Sparks fly as it bursts, as far as the burst reaches.
            var popSparks = Sparks()
            popSparks.reach = 0.9
            popSparks.life = 0.4

            var shockwaveSparks = Sparks()
            shockwaveSparks.count = 22
            shockwaveSparks.reach = 1.6
            shockwaveSparks.life = 0.6

            var snapSparks = Sparks()
            snapSparks.count = 10
            snapSparks.reach = 0.7
            snapSparks.life = 0.3

            return [
                StylePreset(name: "Pop", style: base, neon: popNeon, sparks: popSparks),
                StylePreset(name: "Shockwave", style: shockwave, neon: shockwaveNeon, sparks: shockwaveSparks),
                StylePreset(name: "Snap", style: snap, neon: snapNeon, sparks: snapSparks)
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

    /// Whether a distortion effect is on.
    public var hasDistortion: Bool {
        return Effect.allCases.contains { effect in
            return effect.isDistortion && self.isOn(effect: effect)
        }
    }

    /// Whether an effect is on. Effects this style doesn't offer are never on.
    public func isOn(effect: Effect) -> Bool {
        if !self.indicator.effects.contains(effect) {
            return false
        }

        switch effect {
        case .neon:
            return self.neon.enabled

        case .plasma:
            return self.plasma.enabled

        case .radiant:
            return self.radiant.enabled

        case .prism:
            return self.prism.enabled

        case .sparks:
            return self.sparks.enabled

        case .glint:
            return self.glint.enabled

        case .charge:
            return self.charge.enabled

        case .ripple:
            return self.ripple.enabled

        case .glass:
            return self.glass.enabled

        case .dent:
            return self.dent.enabled

        case .shockwave:
            return self.shockwave.enabled

        case .smear:
            return self.smear.enabled

        case .glitch:
            return self.glitch.enabled
        }
    }

    /// This style with an effect turned on or off. Turning one on loads the current preset's
    /// tuning for it (the effect's defaults, if the style is Custom). Distortions are one at a
    /// time (each redraws the app its own way), so turning one on turns the others off;
    /// lighting effects only add light, and any number can be on.
    public func turning(effect: Effect, on: Bool) -> TouchStyle {
        var style = self

        if self.isOn(effect: effect) != on {
            style.set(effect: effect, on: on, tunedBy: self.preset)
        }

        if on && effect.isDistortion {
            for other in Effect.allCases where other.isDistortion && other != effect {
                style.set(effect: other, on: false, tunedBy: self.preset)
            }
        }

        return style
    }

    /// The distortion effect that's on, if any.
    public var distortion: Effect? {
        return Effect.allCases.first { effect in
            return effect.isDistortion && self.isOn(effect: effect)
        }
    }

    /// Turns an effect on, with a preset's tuning for it (the defaults, with no preset), or off.
    mutating func set(effect: Effect, on: Bool, tunedBy preset: StylePreset?) {
        let on = on && self.indicator.effects.contains(effect)

        switch effect {
        case .neon:
            if on {
                self.neon = preset?.neon ?? Neon()
            }

            self.neon.enabled = on

        case .radiant:
            if on {
                self.radiant = preset?.radiant ?? Radiant()
            }

            self.radiant.enabled = on

        case .plasma:
            if on {
                self.plasma = preset?.plasma ?? Plasma()
            }

            self.plasma.enabled = on

        case .prism:
            if on {
                self.prism = preset?.prism ?? Prism()
            }

            self.prism.enabled = on

        case .sparks:
            if on {
                self.sparks = preset?.sparks ?? Sparks()
            }

            self.sparks.enabled = on

        case .glint:
            if on {
                self.glint = preset?.glint ?? Glint()
            }

            self.glint.enabled = on

        case .charge:
            if on {
                self.charge = preset?.charge ?? Charge()
            }

            self.charge.enabled = on

        case .ripple:
            if on {
                self.ripple = preset?.ripple ?? WaterRipple()
            }

            self.ripple.enabled = on

        case .glass:
            if on {
                self.glass = preset?.glass ?? Glass()
            }

            self.glass.enabled = on

        case .dent:
            if on {
                self.dent = preset?.dent ?? Dent()
            }

            self.dent.enabled = on

        case .shockwave:
            if on {
                self.shockwave = preset?.shockwave ?? Shockwave()
            }

            self.shockwave.enabled = on

        case .smear:
            if on {
                self.smear = preset?.smear ?? Smear()
            }

            self.smear.enabled = on

        case .glitch:
            if on {
                self.glitch = preset?.glitch ?? Glitch()
            }

            self.glitch.enabled = on
        }
    }

    /// The preset this style is (ignoring color, size and effects), or nil if it's been customized.
    public var preset: StylePreset? {
        return Self.presets(kind: self.indicator).first { preset in
            return preset.matches(style: self)
        }
    }
}

extension IndicatorKind {

    /// The effects this style offers: only the ones tuned to look good on it.
    public var effects: [Effect] {
        switch self {
        case .ring:
            return [.neon, .plasma, .prism, .sparks, .glint, .charge, .ripple, .glass, .dent, .shockwave, .smear, .glitch]

        case .halo:
            return [.radiant, .prism, .glint, .charge, .ripple, .glass, .dent, .shockwave, .smear, .glitch]

        case .sonar:
            return [.neon, .plasma, .prism, .ripple, .shockwave]

        case .ringBurst:
            return [.neon, .plasma, .prism, .sparks, .glint, .charge, .ripple, .dent, .shockwave, .smear, .glitch]

        case .fire:
            return []
        }
    }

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

extension Effect {
    public var title: String {
        switch self {
        case .neon:
            return "Neon"

        case .plasma:
            return "Plasma"

        case .radiant:
            return "Radiant"

        case .prism:
            return "Prism"

        case .sparks:
            return "Sparks"

        case .glint:
            return "Glint"

        case .charge:
            return "Charge"

        case .ripple:
            return "Ripple"

        case .glass:
            return "Glass"

        case .dent:
            return "Dent"

        case .shockwave:
            return "Shockwave"

        case .smear:
            return "Smear"

        case .glitch:
            return "Glitch"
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

        case .comet:
            return "Comet"
        }
    }
}
