package com.example.gestures.hold

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

class HoldViewModel {
    enum class ViewState {
        UNPINNED,
        PINNED,
    }

    var viewState by mutableStateOf(ViewState.UNPINNED)
        private set
    var isPressing by mutableStateOf(false)
        private set

    val isPinned: Boolean
        get() = this.viewState == ViewState.PINNED

    val stateText: String
        get() = if (this.isPinned) "Pinned" else "Not pinned"

    fun press(pressing: Boolean) {
        this.isPressing = pressing
    }

    fun toggle() {
        this.viewState = if (this.isPinned) ViewState.UNPINNED else ViewState.PINNED
    }

    companion object {
        /** How long a press must last to pin or unpin, in milliseconds. */
        const val HOLD_MILLIS = 800L
    }
}
