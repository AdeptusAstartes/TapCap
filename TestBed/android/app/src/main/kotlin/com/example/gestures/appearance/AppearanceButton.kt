package com.example.gestures.appearance

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.DarkMode
import androidx.compose.material.icons.filled.LightMode
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.example.gestures.Palette
import com.example.gestures.pressScale

/** Switches the app between dark and light. */
@Composable
fun AppearanceButton(modifier: Modifier = Modifier) {
    val viewModel = LocalAppearance.current
    val interactions = remember { MutableInteractionSource() }
    val pressed by interactions.collectIsPressedAsState()

    Box(
        modifier = modifier
            .testTag(tag = "appearanceButton")
            .pressScale(pressed = pressed)
            .size(size = 44.dp)
            .clip(shape = CircleShape)
            .background(color = Palette.surface)
            .clickable(interactionSource = interactions, indication = null) {
                viewModel.toggle()
            },
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = if (viewModel.isDark) Icons.Filled.LightMode else Icons.Filled.DarkMode,
            contentDescription = if (viewModel.isDark) "Light mode" else "Dark mode",
            tint = Palette.secondaryInk,
            modifier = Modifier.size(size = 22.dp),
        )
    }
}
