//
//  TouchStyle.swift
//  TapCap
//
//  Created on 12/15/26.
//

import Foundation

/// How a touch appears, holds, and leaves.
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

/// The whole style: how every touch is drawn. Pulses apply to taps and long presses; trails to swipes.
public struct TouchStyle: Equatable, Codable, Sendable {
    public var indicator: IndicatorKind = .ring

    /// The preset the style was last set from, by name ("Trace"), kept when its settings are changed so the
    /// editor knows what they were changed from. Empty if none was picked (files from before it was saved). It
    /// changes nothing drawn.
    public var presetName: String = ""

    /// The preset of the person's own it was last set from (`CustomPreset`), by its ID, which stays the same when
    /// it's renamed. `presetName` is then the built-in one that was made from. Empty if it came from a built-in
    /// one. It changes nothing drawn.
    public var customPresetID: String = ""

    /// The touch's own size: the diameter of the area the finger covers, in video pixels.
    /// Pulses, rings, and flames can reach beyond it.
    public var touchSize: Double = 117

    /// "#RRGGBB", or "#RRGGBBAA" when it isn't fully opaque. A string, so the TapCap file stays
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

    /// Each style's own settings.
    public var ring = RingSettings()
    public var disc = DiscSettings()
    public var fire = FireSettings()

    /// Every effect's settings, and whether each is on.
    public var effects = EffectSettings()

    /// Maestro's flings can be shorter than a frame (0.03 s), so swipes are drawn over at least this long.
    public var minimumSwipe: Double = 0.12

    /// Whether the two draw the same touches: everything but which presets it's from, which only says where a
    /// style came from.
    public func drawsLike(other: TouchStyle) -> Bool {
        var other = other
        other.presetName = self.presetName
        other.customPresetID = self.customPresetID
        return self == other
    }

    /// The look's color, or white if `color` isn't a valid "#RRGGBB" or "#RRGGBBAA".
    public var rgbColor: RGBColor {
        return RGBColor(hex: self.color) ?? .white
    }

    public init() {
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
