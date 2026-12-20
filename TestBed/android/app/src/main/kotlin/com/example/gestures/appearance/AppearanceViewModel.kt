package com.example.gestures.appearance

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf

/**
 * Whether the app is dark or light. It always starts dark, whatever the emulator is set to, because
 * TapCap starts the app and can't choose the emulator's appearance.
 */
class AppearanceViewModel {
    var isDark by mutableStateOf(true)
        private set

    fun toggle() {
        this.isDark = !this.isDark
    }
}

/** The app's appearance, for the palette and the button that changes it. */
val LocalAppearance = staticCompositionLocalOf { AppearanceViewModel() }
