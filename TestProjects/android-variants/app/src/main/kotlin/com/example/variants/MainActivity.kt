package com.example.variants

import android.app.Activity
import android.os.Bundle
import android.view.Gravity
import android.widget.Button
import android.widget.FrameLayout

/** One button that counts its taps, made with Android's older views instead of Compose. */
class MainActivity : Activity() {
    private var taps = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val button = Button(this)
        button.id = R.id.tapButton
        button.text = this.packageName
        button.setOnClickListener {
            this.taps += 1
            button.text = "Taps: ${this.taps}"
        }

        val layout = FrameLayout(this)
        layout.addView(button, FrameLayout.LayoutParams(600, 300, Gravity.CENTER))
        this.setContentView(layout)
    }
}
