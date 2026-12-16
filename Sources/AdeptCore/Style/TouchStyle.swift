//
//  TouchStyle.swift
//  Adept
//
//  Created on 12/15/26.
//

import Foundation

/// A color without alpha. Files store colors as "#RRGGBB" strings (see `TouchStyle.color`).
public struct RGBColor: Equatable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public static let white = RGBColor(red: 1, green: 1, blue: 1)

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init?(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex

        guard digits.count == 6, let value = Int(digits, radix: 16) else {
            return nil
        }

        red = Double((value >> 16) & 0xFF) / 255
        green = Double((value >> 8) & 0xFF) / 255
        blue = Double(value & 0xFF) / 255
    }

    public var hex: String {
        let red = Int((self.red * 255).rounded())
        let green = Int((self.green * 255).rounded())
        let blue = Int((self.blue * 255).rounded())
        return String(format: "#%02X%02X%02X", red, green, blue)
    }

    /// Premultiplied RGBA for the GPU.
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

/// An expanding ring under a tap.
public struct Ripple: Equatable, Codable, Sendable {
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

/// The whole style: how every touch is drawn. Ripples apply to taps and long presses; trails to swipes.
public struct TouchStyle: Equatable, Codable, Sendable {
    public var indicator: IndicatorKind = .ring

    /// The touch's own size: the diameter of the area the finger covers, in video pixels.
    /// Ripples, rings, bursts and flames can reach beyond it.
    public var touchSize: Double = 117

    /// "#RRGGBB". A string, so the Adept file stays readable without a hand-written coder.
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
    public var ripple = Ripple()
    public var trail = Trail()
    public var settings = IndicatorSettings()

    /// Maestro's flings can be shorter than a frame (0.03 s), so swipes are drawn over at least this long.
    public var minimumSwipe: Double = 0.12

    /// The look's color, or white if `color` isn't a valid "#RRGGBB".
    public var rgbColor: RGBColor {
        return RGBColor(hex: self.color) ?? .white
    }

    public init() {
    }
}
