//
//  Theme.swift
//  Adept
//
//  Created on 12/16/26.
//

import SwiftUI

/// The palette, shared with the Android app's `Theme.kt` so both look the same side by side.
enum Theme {
    static let background = Color(hex: 0xF5F3FA)
    static let surface = Color.white
    static let ink = Color(hex: 0x1E1B2E)
    static let secondaryInk = Color(hex: 0x6B6880)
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
}
