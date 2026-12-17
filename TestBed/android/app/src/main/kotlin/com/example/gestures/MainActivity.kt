package com.example.gestures

import android.content.pm.ApplicationInfo
import android.graphics.Color
import android.os.Bundle
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import com.example.gestures.appearance.AppearanceViewModel
import com.example.gestures.appearance.LocalAppearance

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val appearance = AppearanceViewModel()
        setContent {
            // Keeps the status bar's text readable when the app turns dark or light.
            val bars = SystemBarStyle.auto(lightScrim = Color.TRANSPARENT, darkScrim = Color.TRANSPARENT) { resources ->
                appearance.isDark
            }
            LaunchedEffect(key1 = appearance.isDark) {
                enableEdgeToEdge(statusBarStyle = bars, navigationBarStyle = bars)
            }

            CompositionLocalProvider(LocalAppearance provides appearance) {
                GesturesApp()
            }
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
