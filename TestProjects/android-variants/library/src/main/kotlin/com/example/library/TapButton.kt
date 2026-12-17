package com.example.library

import android.content.Context
import android.widget.Button

/** A button that counts its taps. */
class TapButton(context: Context) : Button(context) {
    private var taps = 0

    init {
        this.text = "Taps: 0"
        this.setOnClickListener {
            this.taps += 1
            this.text = "Taps: ${this.taps}"
        }
    }
}
