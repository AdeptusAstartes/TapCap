package com.example.gestures.zoom

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue

class ZoomViewModel {
    var scale by mutableFloatStateOf(1f)
        private set

    /** Applies a pinch step. */
    fun pinch(magnification: Float) {
        this.scale = (this.scale * magnification).coerceIn(minimumValue = 1f, maximumValue = 4f)
    }
}
