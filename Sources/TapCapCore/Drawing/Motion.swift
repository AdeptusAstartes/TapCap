//
//  Motion.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

/// The small bits of math every style and effect animates with.
enum Motion {

    /// Fast at first, slowing to a stop: 0 at 0, 1 at 1 (cubic).
    static func easeOut(value: Double) -> Double {
        let clamped = self.clamp(value: value)
        return 1 - pow(1 - clamped, 3)
    }

    /// 0 below `low`, 1 above `high`, and a smooth S-curve between.
    static func smoothstep(from low: Double, to high: Double, value: Double) -> Double {
        let share = self.clamp(value: (value - low) / (high - low))
        return share * share * (3 - 2 * share)
    }

    static func clamp(value: Double) -> Double {
        return min(max(value, 0), 1)
    }

    /// A fixed pseudo-random value in 0..<1 for one touch (`seed`, its start time), an index, and
    /// a salt that picks which property it's for, so a frame always draws the same. SplitMix64.
    static func random(seed: Double, index: Int, salt: Int) -> Double {
        var value = seed.bitPattern &+ UInt64(truncatingIfNeeded: index) &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(truncatingIfNeeded: salt) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        value = value ^ (value >> 31)
        return Double(value >> 11) / Double(UInt64(1) << 53)
    }

    static func simdPoint(from point: VideoPoint) -> SIMD2<Float> {
        return SIMD2<Float>(Float(point.x), Float(point.y))
    }

    /// A color a share of the way to white (0 is the color, 1 is white), keeping its opacity.
    static func whitened(color: RGBColor, by share: Double) -> RGBColor {
        return RGBColor(red: color.red + (1 - color.red) * share, green: color.green + (1 - color.green) * share,
                        blue: color.blue + (1 - color.blue) * share, alpha: color.alpha)
    }
}
