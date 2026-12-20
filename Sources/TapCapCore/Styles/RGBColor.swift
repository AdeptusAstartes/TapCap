//
//  RGBColor.swift
//  TapCap
//
//  Created on 12/17/26.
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

    /// Premultiplied RGBA for the GPU, ignoring `alpha` (the composer applies it to everything a
    /// touch draws at once, including colors made from this one, like white-hot sparks).
    func premultiplied(opacity: Double) -> SIMD4<Float> {
        let alpha = Float(min(max(opacity, 0), 1))
        return SIMD4<Float>(Float(red) * alpha, Float(green) * alpha, Float(blue) * alpha, alpha)
    }
}
