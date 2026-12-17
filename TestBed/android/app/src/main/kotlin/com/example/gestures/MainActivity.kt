package com.example.gestures

import android.content.pm.ApplicationInfo
import android.os.Bundle
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            GesturesApp()
        }
    }

    /** Debug builds log every touch the window receives (see `TouchLog`) before handing it on unchanged. */
    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        if (this.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0) {
            TouchLog.log(event = ev, rotation = this.display.rotation)
        }

        return super.dispatchTouchEvent(ev)
    }
}
