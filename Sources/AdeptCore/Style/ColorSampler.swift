//
//  ColorSampler.swift
//  Adept
//
//  Created on 12/15/26.
//

import CoreVideo
import Foundation

/// Picks an indicator color from the footage under a touch.
///
/// It looks at the frame just before the touch (a pressed button can change color) and takes the
/// most vivid color near the touch point, not an average: a tap on blue text over a dark
/// background should come out blue, not navy.
public enum ColorSampler {

    /// The sampled color, or nil if the area has no real color (white, black, gray).
    ///
    /// - Parameter frame: a BGRA frame.
    public static func color(in frame: CVPixelBuffer, at point: VideoPoint, settings: ColorSampling) -> RGBColor? {
        CVPixelBufferLockBaseAddress(frame, .readOnly)

        defer {
            CVPixelBufferUnlockBaseAddress(frame, .readOnly)
        }

        guard let base = CVPixelBufferGetBaseAddress(frame)?.assumingMemoryBound(to: UInt8.self) else {
            return nil
        }

        let width = CVPixelBufferGetWidth(frame)
        let height = CVPixelBufferGetHeight(frame)
        let rowBytes = CVPixelBufferGetBytesPerRow(frame)
        let radius = Int(settings.radius.rounded())
        let centerX = Int(point.x.rounded())
        let centerY = Int(point.y.rounded())

        var best: (vividness: Double, color: RGBColor)?

        for y in max(centerY - radius, 0)..<min(centerY + radius + 1, height) {
            for x in max(centerX - radius, 0)..<min(centerX + radius + 1, width) {
                let dx = x - centerX
                let dy = y - centerY

                if dx * dx + dy * dy > radius * radius {
                    continue
                }

                let pixel = base + y * rowBytes + x * 4
                let color = RGBColor(red: Double(pixel[2]) / 255, green: Double(pixel[1]) / 255, blue: Double(pixel[0]) / 255)
                let vividness = vividness(of: color)

                if best == nil || vividness > best!.vividness {
                    best = (vividness, color)
                }
            }
        }

        guard let best, best.vividness >= settings.minimumVividness else {
            return nil
        }

        return best.color
    }

    /// Saturation times brightness (which works out to the spread between the strongest and
    /// weakest channel): high for strong colors, low for grays and dark pixels.
    static func vividness(of color: RGBColor) -> Double {
        return max(color.red, color.green, color.blue) - min(color.red, color.green, color.blue)
    }
}
