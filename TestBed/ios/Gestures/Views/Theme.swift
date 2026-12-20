//
//  Theme.swift
//  TapCap
//
//  Created on 12/16/26.
//

import SwiftUI

/// The palette, shared with the Android app's `Theme.kt` so both look the same side by side. It's dark or
/// light with the app (see `AppearanceViewModel`).
enum Theme {
    static let background = Color(light: 0xF5F3FA, dark: 0x13111C)
    static let surface = Color(light: 0xFFFFFF, dark: 0x221F30)
    static let ink = Color(light: 0x1E1B2E, dark: 0xF5F3FA)
    static let secondaryInk = Color(light: 0x6B6880, dark: 0xA5A1BA)
    static let dots = Color(light: 0xE1E2FC, dark: 0x3D3B7D)
    static let tap = Color(hex: 0xFF5A5F)
    static let swipe = Color(hex: 0x14B8A6)
    static let drag = Color(hex: 0x6366F1)
    static let hold = Color(hex: 0xF59E0B)
    static let zoom = Color(hex: 0xA855F7)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// A color that changes when the app is dark or light.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }
}
