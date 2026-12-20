//
//  SunsetPicture.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

/// A sunset over mountains, drawn in code so the app needs no image assets. Same shapes as the Android app's.
struct SunsetPicture: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let rect = CGRect(origin: .zero, size: size)

            // Sky.
            context.fill(Path(rect), with: .linearGradient(
                Gradient(colors: [Color(hex: 0x312E81), Color(hex: 0x7C3AED), Color(hex: 0xF472B6), Color(hex: 0xFDBA74)]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: h * 0.75)
            ))

            // Stars.
            let stars: [(CGFloat, CGFloat)] = [(0.12, 0.08), (0.3, 0.15), (0.52, 0.06), (0.7, 0.12), (0.88, 0.07), (0.2, 0.25), (0.8, 0.22), (0.62, 0.2)]
            for (x, y) in stars {
                context.fill(Path(ellipseIn: CGRect(x: x * w - 2, y: y * h - 2, width: 4, height: 4)), with: .color(.white.opacity(0.8)))
            }

            // Sun.
            let sun = CGRect(x: w * 0.5 - h * 0.14, y: h * 0.4 - h * 0.14, width: h * 0.28, height: h * 0.28)
            context.fill(Path(ellipseIn: sun.insetBy(dx: -h * 0.05, dy: -h * 0.05)), with: .color(Color(hex: 0xFDE68A).opacity(0.3)))
            context.fill(Path(ellipseIn: sun), with: .color(Color(hex: 0xFDE68A)))

            // Three mountain ranges, back to front.
            let ranges: [(UInt32, [(CGFloat, CGFloat)])] = [
                (0x9D4EDD, [(0, 0.62), (0.18, 0.46), (0.34, 0.58), (0.55, 0.42), (0.75, 0.56), (0.9, 0.48), (1, 0.55)]),
                (0x5B21B6, [(0, 0.72), (0.22, 0.56), (0.4, 0.68), (0.62, 0.54), (0.82, 0.7), (1, 0.6)]),
                (0x2E1065, [(0, 0.84), (0.25, 0.7), (0.5, 0.82), (0.72, 0.68), (1, 0.8)]),
            ]
            for (hex, peaks) in ranges {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h))
                for (x, y) in peaks {
                    path.addLine(to: CGPoint(x: x * w, y: y * h))
                }

                path.addLine(to: CGPoint(x: w, y: h))
                path.closeSubpath()
                context.fill(path, with: .color(Color(hex: hex)))
            }
        }
    }
}
