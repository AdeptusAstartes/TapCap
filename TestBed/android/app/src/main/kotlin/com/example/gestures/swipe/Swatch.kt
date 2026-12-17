package com.example.gestures.swipe

data class Swatch(val number: Int, val name: String, val hex: Long) {
    companion object {
        /** The same 30 swatches, in the same order, as the iOS app's list. */
        val all: List<Swatch> = listOf(
            "Coral" to 0xFF6F61L, "Tangerine" to 0xFF9F1CL, "Saffron" to 0xF4C430L, "Lime" to 0xA3E635L, "Mint" to 0x3EB489L,
            "Jade" to 0x00A86BL, "Teal" to 0x14B8A6L, "Lagoon" to 0x06B6D4L, "Sky" to 0x38BDF8L, "Azure" to 0x3B82F6L,
            "Cobalt" to 0x2550D9L, "Indigo" to 0x6366F1L, "Iris" to 0x7C6CF2L, "Violet" to 0x8B5CF6L, "Orchid" to 0xDA70D6L,
            "Magenta" to 0xD946EFL, "Fuchsia" to 0xEC4899L, "Rose" to 0xF43F5EL, "Ruby" to 0xE0115FL, "Crimson" to 0xDC143CL,
            "Brick" to 0xB7410EL, "Copper" to 0xB87333L, "Amber" to 0xF59E0BL, "Honey" to 0xEBA937L, "Olive" to 0x808000L,
            "Moss" to 0x8A9A5BL, "Sage" to 0x9CAF88L, "Pine" to 0x01796FL, "Slate" to 0x64748BL, "Charcoal" to 0x36454FL,
        ).mapIndexed { index, entry ->
            Swatch(number = index + 1, name = entry.first, hex = entry.second)
        }
    }
}
