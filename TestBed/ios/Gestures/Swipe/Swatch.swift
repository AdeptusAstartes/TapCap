//
//  Swatch.swift
//  TapCap
//
//  Created on 12/16/26.
//

import Foundation

struct Swatch: Identifiable {
    let number: Int
    let name: String
    let hex: UInt32

    var id: Int {
        self.number
    }

    /// The same 30 swatches, in the same order, as the Android app's list.
    static let all: [Swatch] = [
        ("Coral", 0xFF6F61), ("Tangerine", 0xFF9F1C), ("Saffron", 0xF4C430), ("Lime", 0xA3E635), ("Mint", 0x3EB489),
        ("Jade", 0x00A86B), ("Teal", 0x14B8A6), ("Lagoon", 0x06B6D4), ("Sky", 0x38BDF8), ("Azure", 0x3B82F6),
        ("Cobalt", 0x2550D9), ("Indigo", 0x6366F1), ("Iris", 0x7C6CF2), ("Violet", 0x8B5CF6), ("Orchid", 0xDA70D6),
        ("Magenta", 0xD946EF), ("Fuchsia", 0xEC4899), ("Rose", 0xF43F5E), ("Ruby", 0xE0115F), ("Crimson", 0xDC143C),
        ("Brick", 0xB7410E), ("Copper", 0xB87333), ("Amber", 0xF59E0B), ("Honey", 0xEBA937), ("Olive", 0x808000),
        ("Moss", 0x8A9A5B), ("Sage", 0x9CAF88), ("Pine", 0x01796F), ("Slate", 0x64748B), ("Charcoal", 0x36454F),
    ].enumerated().map { index, entry in
        Swatch(number: index + 1, name: entry.0, hex: entry.1)
    }
}
