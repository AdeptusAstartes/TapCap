package com.example.gestures

import android.content.res.Configuration
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.gestures.appearance.AppearanceButton
import com.example.gestures.appearance.LocalAppearance

/**
 * The palette, shared with the iOS app's `Theme.swift` so both look the same side by side. It's dark or
 * light with the app (see `AppearanceViewModel`).
 */
object Palette {
    val tap = Color(0xFFFF5A5F)
    val swipe = Color(0xFF14B8A6)
    val drag = Color(0xFF6366F1)
    val hold = Color(0xFFF59E0B)
    val zoom = Color(0xFFA855F7)

    val background: Color
        @Composable get() = this.adaptive(light = 0xFFF5F3FA, dark = 0xFF13111C)
    val surface: Color
        @Composable get() = this.adaptive(light = 0xFFFFFFFF, dark = 0xFF221F30)
    val ink: Color
        @Composable get() = this.adaptive(light = 0xFF1E1B2E, dark = 0xFFF5F3FA)
    val secondaryInk: Color
        @Composable get() = this.adaptive(light = 0xFF6B6880, dark = 0xFFA5A1BA)
    val dots: Color
        @Composable get() = this.adaptive(light = 0xFFE1E2FC, dark = 0xFF3D3B7D)

    @Composable
    private fun adaptive(light: Long, dark: Long): Color {
        return Color(if (LocalAppearance.current.isDark) dark else light)
    }
}

/** A screen's title block: a colored kicker, a title, and a hint, with the dark/light button. */
@Composable
fun ScreenHeader(kicker: String, title: String, hint: String, tint: Color, modifier: Modifier = Modifier) {
    Box(modifier = modifier) {
        Column(verticalArrangement = Arrangement.spacedBy(space = 6.dp)) {
            Text(text = kicker.uppercase(), color = tint, fontSize = 12.sp, fontWeight = FontWeight.Black, letterSpacing = 1.5.sp)
            Text(text = title, color = Palette.ink, fontSize = 32.sp, fontWeight = FontWeight.Bold, lineHeight = 38.sp)
            Text(text = hint, color = Palette.secondaryInk, fontSize = 16.sp)
        }

        AppearanceButton(modifier = Modifier.align(alignment = Alignment.TopEnd))
    }
}

/** Puts the header above the content in portrait, and beside it in landscape. */
@Composable
fun ScreenLayout(kicker: String, title: String, hint: String, tint: Color, content: @Composable () -> Unit) {
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    val modifier = Modifier
        .fillMaxSize()
        .background(color = Palette.background)
        .padding(start = 24.dp, top = 16.dp, end = 24.dp, bottom = 8.dp)

    if (landscape) {
        Row(modifier = modifier, horizontalArrangement = Arrangement.spacedBy(space = 32.dp)) {
            ScreenHeader(kicker = kicker, title = title, hint = hint, tint = tint, modifier = Modifier.width(width = 260.dp))
            content()
        }
    } else {
        Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(space = 24.dp)) {
            ScreenHeader(kicker = kicker, title = title, hint = hint, tint = tint, modifier = Modifier.fillMaxWidth())
            content()
        }
    }
}

/** Shrinks something while it's held, so a touch shows up on screen the moment it lands. */
@Composable
fun Modifier.pressScale(pressed: Boolean, pressedScale: Float = 0.9f): Modifier {
    val scale by animateFloatAsState(
        targetValue = if (pressed) pressedScale else 1f,
        animationSpec = spring(dampingRatio = 0.6f, stiffness = Spring.StiffnessMedium),
        label = "pressScale",
    )
    return this.graphicsLayer {
        scaleX = scale
        scaleY = scale
    }
}
