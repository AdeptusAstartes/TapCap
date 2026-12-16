//
//  TouchStyle.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// A color and its opacity. Files store colors as "#RRGGBB", or "#RRGGBBAA" when they aren't
/// fully opaque (see `TouchStyle.color`).
public struct RGBColor: Equatable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    /// Opacity, 0 to 1. Everything drawn in the color fades with it.
    public var alpha: Double

    public static let white = RGBColor(red: 1, green: 1, blue: 1)

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// "#RRGGBB" or "#RRGGBBAA", with or without the "#".
    public init?(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex

        guard digits.count == 6 || digits.count == 8, let value = UInt32(digits, radix: 16) else {
            return nil
        }

        let rgb = digits.count == 8 ? value >> 8 : value
        red = Double((rgb >> 16) & 0xFF) / 255
        green = Double((rgb >> 8) & 0xFF) / 255
        blue = Double(rgb & 0xFF) / 255
        alpha = digits.count == 8 ? Double(value & 0xFF) / 255 : 1
    }

    /// "#RRGGBB" when fully opaque, "#RRGGBBAA" otherwise.
    public var hex: String {
        let red = Int((self.red * 255).rounded())
        let green = Int((self.green * 255).rounded())
        let blue = Int((self.blue * 255).rounded())
        let alpha = Int((min(max(self.alpha, 0), 1) * 255).rounded())

        if alpha == 255 {
            return String(format: "#%02X%02X%02X", red, green, blue)
        }

        return String(format: "#%02X%02X%02X%02X", red, green, blue, alpha)
    }

    /// Premultiplied RGBA for the GPU, ignoring `alpha` (the drawer applies it to everything a
    /// touch draws at once, including colors made from this one, like white-hot sparks).
    func premultiplied(opacity: Double) -> SIMD4<Float> {
        let alpha = Float(min(max(opacity, 0), 1))
        return SIMD4<Float>(Float(red) * alpha, Float(green) * alpha, Float(blue) * alpha, alpha)
    }
}

/// The shapes Adept can draw for a touch. Each one animates its own way.
public enum IndicatorKind: String, CaseIterable, Codable, Sendable {
    case ring
    case halo
    case sonar
    case ringBurst
    case fire
}

/// How a touch appears, holds and leaves.
public struct Timing: Equatable, Codable, Sendable {

    /// Seconds to grow in, from `startScale` of full size.
    public var popIn: Double = 0.08
    public var startScale: Double = 0.6

    /// Seconds a tap stays before fading (swipes stay until the finger lifts).
    public var hold: Double = 0.2

    public var fadeOut: Double = 0.22

    /// How much bigger the indicator gets while it fades (0.15 is 15%).
    public var swell: Double = 0.15

    /// Spring motion: the press overshoots and settles instead of easing in.
    public var spring: Bool = false

    /// How far a spring overshoots (0 is none, 1 is a lot).
    public var springBounce: Double = 0.4

    public init() {
    }
}

/// A ring that spreads out from a tap. (Called "ripple" before format 3; Ripple is now the water effect.)
public struct Pulse: Equatable, Codable, Sendable {
    public var enabled: Bool = true
    public var delay: Double = 0.05
    public var length: Double = 0.45

    /// Final size, as a multiple of the indicator's size.
    public var growth: Double = 2.2
    public var opacity: Double = 0.8

    /// Stroke width, as a fraction of the ring's size.
    public var width: Double = 3.5 / 117

    public init() {
    }
}

public enum TrailKind: String, CaseIterable, Codable, Sendable {
    case none
    case ghosts
    case line
    case dots

    /// A glowing, tapering streak, white-hot near the finger, shedding fine sparkles.
    case comet
}

/// What a moving finger leaves behind.
public struct Trail: Equatable, Codable, Sendable {
    public var kind: TrailKind = .ghosts

    /// Seconds of movement the trail covers.
    public var length: Double = 0.12

    /// Ghost copies, or dots.
    public var count: Int = 6
    public var opacity: Double = 0.35

    /// Width at the finger, as a fraction of the indicator's size (line and dots).
    public var width: Double = 0.5

    /// How much the trail narrows toward its tail (0 is not at all, 1 is to a point).
    public var taper: Double = 0.45

    /// Comet: how many sparkles it sheds (0 is none, 1 is a lot).
    public var sparkle: Double = 0.5

    public init() {
    }
}

/// Shader effects, added on top of a preset. Curated: each style offers only the effects tuned
/// for it (`IndicatorKind.effects`), and a preset can tune an effect its own way.
public enum Effect: String, CaseIterable, Codable, Sendable {

    /// Light only: outlines, pulses and trails become tubes of light.
    case neon

    /// Light only: the ring becomes turbulent energy flowing around it.
    case plasma

    /// Light only: a light source at the finger, white-hot in the middle, shimmering.
    case radiant

    /// The color turns through the rainbow, like oil on water. Replaces the style's color.
    case prism

    /// Light only: sparks thrown out from the touch, slowing and fading.
    case sparks

    /// Light only: a four-point star twinkles on the ring's edge, like light catching glass.
    case glint

    /// Light only, taps and long presses: light gathers while the finger is down, then flashes
    /// out as it lifts.
    case charge

    /// Distortion: a water ripple spreads out through the app's pixels from the touch.
    case ripple

    /// Distortion: a glass lens magnifies what's under the finger and bends it at its rim.
    case glass

    /// Distortion: the screen sinks under the finger like a rubber sheet, then springs back.
    case dent

    /// Distortion: one sharp ring of distortion races out, its edge split into colors.
    case shockwave

    /// Distortion, swipes only: the app is dragged along behind the finger like wet paint.
    case smear

    /// Distortion: slices of the screen jump sideways and its colors split, briefly.
    case glitch

    /// Whether it distorts the app's pixels, so the overlay video carries a copy of them under the
    /// touch (grade the recording and the overlay together, or the copy won't match).
    public var isDistortion: Bool {
        switch self {
        case .ripple, .glass, .dent, .shockwave, .smear, .glitch:
            return true

        case .neon, .plasma, .radiant, .prism, .sparks, .glint, .charge:
            return false
        }
    }
}

/// The Neon effect: outlines, pulses and line trails are drawn as tubes of light, white-hot
/// along their middle, that bloom out into the surrounding screen and flicker on like a neon
/// sign. Replaces the soft glow while it's on.
public struct Neon: Equatable, Codable, Sendable {
    public var enabled: Bool = false

    /// How white-hot the middle of each line is (0 is the plain color, 1 is white).
    public var core: Double = 0.55

    /// How far the light blooms past each line, as a fraction of the touch size.
    public var bloom: Double = 0.3

    public var bloomOpacity: Double = 0.7

    /// How much the light flickers as it switches on, like a neon tube striking (0 is not at all).
    public var flicker: Double = 0.6

    /// Sonar: a fading wake of light inside each ring as it travels out, as a fraction of the
    /// touch size (0 is none).
    public var wake: Double = 0

    public init() {
    }
}

/// The Radiant effect: a light source at the finger, white-hot in the middle and falling off like
/// real light, with a slow shimmer.
public struct Radiant: Equatable, Codable, Sendable {
    public var enabled: Bool = false

    /// How white-hot the middle is (0 is the plain color, 1 is white).
    public var core: Double = 0.8

    /// How far the light reaches, as a multiple of the touch size.
    public var reach: Double = 1.1

    /// How tightly the light gathers in the middle (higher falls off faster).
    public var falloff: Double = 4

    public var opacity: Double = 0.9

    /// How much the light shimmers (0 is steady).
    public var shimmer: Double = 0.3

    public init() {
    }
}

/// The Plasma effect: the ring is drawn as turbulent energy flowing around it, which wobbles
/// the tube and swells and thins its light. Uses Neon's light when Neon is on too.
public struct Plasma: Equatable, Codable, Sendable {
    public var enabled: Bool = false

    /// How turbulent it is (0 is a steady tube).
    public var turbulence: Double = 0.8

    /// How fast it flows around the ring, in radians a second.
    public var speed: Double = 2.5

    /// How white-hot the middle of the tube is, and how far its light blooms (a fraction of the
    /// touch size), when Neon isn't on.
    public var core: Double = 0.5
    public var bloom: Double = 0.3

    public init() {
    }
}

/// The Prism effect: the color turns through the rainbow, around the indicator and over time.
/// White-hot light (a neon core, a spark) stays white.
public struct Prism: Equatable, Codable, Sendable {
    public var enabled: Bool = false

    /// How strongly (1 is full rainbow colors).
    public var amount: Double = 1

    /// Turns of the color wheel a second.
    public var speed: Double = 0.35

    /// Rainbows around the indicator.
    public var bands: Double = 1

    public init() {
    }
}

/// The Glint effect: a four-point star twinkles on the top right of the ring's edge, like light
/// catching glass. As the finger lands on a tap or long press, as it lifts from a swipe, and as
/// a Ring Burst bursts.
public struct Glint: Equatable, Codable, Sendable {
    public var enabled: Bool = false

    /// The star's width, as a multiple of the touch size.
    public var size: Double = 0.9

    /// Seconds it lasts.
    public var life: Double = 0.35

    /// How far it turns while it lasts, in degrees.
    public var spin: Double = 25

    public init() {
    }
}

/// The Charge effect, for taps and long presses: light fills the touch and motes are drawn in
/// while the finger is down, then it flashes out as it lifts. A tap charges fully in its brief
/// hold; a long press over `fullAfter`, so it flashes brighter the longer it was held.
public struct Charge: Equatable, Codable, Sendable {
    public var enabled: Bool = false

    /// Seconds of holding a long press to charge fully.
    public var fullAfter: Double = 1

    /// How big the flash gets, as a multiple of the touch size, and how long it lasts.
    public var flash: Double = 1.6
    public var flashLength: Double = 0.3

    /// Motes of light drawn in while charging.
    public var motes: Int = 8

    public init() {
    }
}

/// The Ripple effect: a water ripple spreads out through the app's pixels, with light catching
/// its crests. As the finger lands on a tap or long press, where it lifts from a swipe, and as a
/// Ring Burst bursts.
public struct WaterRipple: Equatable, Codable, Sendable {
    public var enabled: Bool = false

    /// How far the water rises and falls, as a fraction of the touch size.
    public var strength: Double = 0.14

    /// The distance between crests, as a fraction of the touch size.
    public var wavelength: Double = 0.3

    /// How far it spreads, as a multiple of the touch size, and in how many seconds.
    public var reach: Double = 3
    public var length: Double = 1.1

    /// Light on the crests and shade in the troughs (0 is none).
    public var highlight: Double = 0.6

    public init() {
    }
}

/// The Glass effect: a lens under the finger that magnifies the app and bends it strongly
/// near its rim, where colors fringe a little, with light along the rim. It follows the finger,
/// appears and fades with the indicator.
public struct Glass: Equatable, Codable, Sendable {
    public var enabled: Bool = false

    /// The lens's size, as a multiple of the touch size.
    public var size: Double = 1.1

    /// How much it magnifies (1 is not at all).
    public var magnify: Double = 1.3

    /// How strongly the rim bends what's under it, as a fraction of the lens's size.
    public var refraction: Double = 0.12

    /// Color fringes at the rim (0 is none).
    public var fringe: Double = 0.4

    /// Light along the rim (0 is none).
    public var highlight: Double = 0.6

    public init() {
    }
}

/// The Dent effect: the screen sinks under the finger like a rubber sheet, drawing the app in
/// toward the touch and shading the hollow, then springs back with a wobble as it lifts. It
/// follows the finger.
public struct Dent: Equatable, Codable, Sendable {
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

/// The Shockwave effect: one sharp ring of distortion races out from the touch, squeezing the
/// app as it passes, its edge split into colors. As the finger lands on a tap or long press,
/// where it lifts from a swipe, and as a Ring Burst bursts.
public struct Shockwave: Equatable, Codable, Sendable {
    public var enabled: Bool = false

    /// How hard it squeezes, as a fraction of the touch size.
    public var strength: Double = 0.12

    /// The ring's thickness, as a fraction of the touch size.
    public var width: Double = 0.14

    /// How far it races out, as a multiple of the touch size, and in how many seconds.
    public var reach: Double = 3.5
    public var length: Double = 0.5

    /// How much its edge splits into colors (0 is none).
    public var split: Double = 0.5

    public init() {
    }
}

/// The Smear effect, for swipes: the app is dragged along behind the finger like wet paint,
/// then settles back after it lifts.
public struct Smear: Equatable, Codable, Sendable {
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

/// The Glitch effect: around the touch, slices of the screen jump sideways and its colors split,
/// flickering for a moment. As the finger lands on a tap or long press, where it lifts from a
/// swipe, and as a Ring Burst bursts.
public struct Glitch: Equatable, Codable, Sendable {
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

/// The Sparks effect: sparks thrown out from the touch that slow down, drop a little and fade.
/// From a tap or long press as the finger lands; from a Ring Burst as it bursts.
public struct Sparks: Equatable, Codable, Sendable {
    public var enabled: Bool = false
    public var count: Int = 14

    /// How far they fly, as a multiple of the touch size.
    public var reach: Double = 1.1

    /// Seconds each lives.
    public var life: Double = 0.5

    /// Thickness, as a fraction of the touch size.
    public var size: Double = 0.035

    public init() {
    }
}

/// Settings that only some indicators use. Every indicator's settings are kept, so switching
/// indicators doesn't lose anything.
public struct IndicatorSettings: Equatable, Codable, Sendable {

    /// Halo: the width of its band of light, as a fraction of the size.
    public var haloWidth: Double = 0.22

    /// Halo: how far the light spreads past the band's edges, as a fraction of the size.
    public var haloSoftness: Double = 0.3

    /// Sonar: rings sent out per touch, the time between them, and how far and long each travels.
    public var sonarRings: Int = 3
    public var sonarInterval: Double = 0.12
    public var sonarGrowth: Double = 2.4
    public var sonarLength: Double = 0.5

    /// Ring Burst (like Cardhop's App Store preview): a dot whose hole opens faster than its
    /// edge grows, ending as a hairline ring. Sizes are fractions of the indicator's size.
    public var burstStart: Double = 0.5
    public var burstEnd: Double = 1.5
    public var burstHoleSpeed: Double = 3
    public var burstLength: Double = 0.45

    /// Fire: how the ring lights, and how long its fire fronts take to light all of it.
    public var fireMode: FireMode = .collide
    public var fireTravel: Double = 0.35

    /// Fire: how far the flames lick out from the ring, as a fraction of its radius.
    public var fireReach: Double = 0.55

    /// Fire: seconds for a swipe's trail of flames to die down (to about a third); 0 leaves no trail.
    public var fireTrail: Double = 0.25

    /// Fire: seconds the ring keeps burning after the finger lifts (and the fronts finish),
    /// then how long it takes to burn out.
    public var fireDwell: Double = 0.15
    public var fireBurnout: Double = 0.6

    public init() {
    }
}

/// The whole style: how every touch is drawn. Pulses apply to taps and long presses; trails to swipes.
public struct TouchStyle: Equatable, Codable, Sendable {
    public var indicator: IndicatorKind = .ring

    /// The touch's own size: the diameter of the area the finger covers, in video pixels.
    /// Pulses, rings, bursts and flames can reach beyond it.
    public var touchSize: Double = 117

    /// "#RRGGBB", or "#RRGGBBAA" when it isn't fully opaque. A string, so the Adept file stays
    /// readable without a hand-written coder.
    public var color: String = "#FFFFFF"

    /// Inside the outline.
    public var fillOpacity: Double = 95.0 / 255

    public var outlineOpacity: Double = 235.0 / 255

    /// Outline width, as a fraction of the size.
    public var outlineWidth: Double = 5.0 / 117

    /// A soft glow behind the indicator, which keeps it visible on light screens.
    public var glowOpacity: Double = 0
    public var glowSize: Double = 1.6

    public var timing = Timing()
    public var pulse = Pulse()
    public var trail = Trail()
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
    public var settings = IndicatorSettings()

    /// Maestro's flings can be shorter than a frame (0.03 s), so swipes are drawn over at least this long.
    public var minimumSwipe: Double = 0.12

    /// The look's color, or white if `color` isn't a valid "#RRGGBB" or "#RRGGBBAA".
    public var rgbColor: RGBColor {
        return RGBColor(hex: self.color) ?? .white
    }

    public init() {
    }
}
