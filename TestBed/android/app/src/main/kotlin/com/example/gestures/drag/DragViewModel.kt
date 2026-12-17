package com.example.gestures.drag

import androidx.compose.foundation.layout.offset
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset

class DragViewModel {
    /** Where the card is, from the board's center, in pixels. */
    var offset by mutableStateOf(Offset.Zero)
        private set
    var isDragging by mutableStateOf(false)
        private set

    fun begin() {
        this.isDragging = true
    }

    /** Moves the card with the finger, keeping it on the board. */
    fun move(delta: Offset, limit: Offset) {
        this.offset = Offset(
            x = (this.offset.x + delta.x).coerceIn(minimumValue = -limit.x, maximumValue = limit.x),
            y = (this.offset.y + delta.y).coerceIn(minimumValue = -limit.y, maximumValue = limit.y),
        )
    }

    fun end() {
        this.isDragging = false
    }
}
