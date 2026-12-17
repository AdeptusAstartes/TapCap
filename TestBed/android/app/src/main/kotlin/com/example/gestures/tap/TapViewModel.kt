package com.example.gestures.tap

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue

class TapViewModel {
    var likes by mutableIntStateOf(0)
        private set

    fun like() {
        this.likes += 1
    }
}
