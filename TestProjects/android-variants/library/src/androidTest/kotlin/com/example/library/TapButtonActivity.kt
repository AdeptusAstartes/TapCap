package com.example.library

import android.app.Activity
import android.os.Bundle

/** Somewhere to show the button, only in the tests. */
class TapButtonActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        this.setContentView(TapButton(context = this))
    }
}
