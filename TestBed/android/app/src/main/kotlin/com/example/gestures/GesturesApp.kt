package com.example.gestures

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Pinch
import androidx.compose.material.icons.filled.PanTool
import androidx.compose.material.icons.filled.Swipe
import androidx.compose.material.icons.filled.TouchApp
import androidx.compose.material.icons.filled.OpenWith
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import com.example.gestures.appearance.LocalAppearance
import com.example.gestures.drag.DragScreen
import com.example.gestures.drag.DragViewModel
import com.example.gestures.hold.HoldScreen
import com.example.gestures.hold.HoldViewModel
import com.example.gestures.swipe.SwipeScreen
import com.example.gestures.tap.TapScreen
import com.example.gestures.tap.TapViewModel
import com.example.gestures.zoom.ZoomScreen
import com.example.gestures.zoom.ZoomViewModel

private enum class GestureTab(val title: String, val icon: ImageVector) {
    TAP("Tap", Icons.Filled.TouchApp),
    SWIPE("Swipe", Icons.Filled.Swipe),
    DRAG("Drag", Icons.Filled.OpenWith),
    HOLD("Hold", Icons.Filled.PanTool),
    ZOOM("Zoom", Icons.Filled.Pinch),
}

/**
 * One tab per gesture. The tab titles are what the tests tap, so they must stay the same on both platforms.
 * Test tags double as resource IDs, so Maestro and UiAutomator find the same IDs as on iOS.
 */
@OptIn(ExperimentalComposeUiApi::class)
@Composable
fun GesturesApp() {
    val tapViewModel = remember { TapViewModel() }
    val dragViewModel = remember { DragViewModel() }
    val holdViewModel = remember { HoldViewModel() }
    val zoomViewModel = remember { ZoomViewModel() }
    var selected by rememberSaveable { mutableIntStateOf(0) }

    val colors = if (LocalAppearance.current.isDark) {
        darkColorScheme(primary = Palette.ink, background = Palette.background)
    } else {
        lightColorScheme(primary = Palette.ink, background = Palette.background)
    }

    MaterialTheme(colorScheme = colors) {
        Scaffold(
            modifier = Modifier.semantics { testTagsAsResourceId = true },
            containerColor = Palette.background,
            bottomBar = {
                NavigationBar(containerColor = Palette.surface) {
                    GestureTab.entries.forEachIndexed { index, tab ->
                        NavigationBarItem(
                            selected = selected == index,
                            onClick = { selected = index },
                            icon = { Icon(imageVector = tab.icon, contentDescription = null) },
                            label = { Text(text = tab.title) },
                            colors = NavigationBarItemDefaults.colors(indicatorColor = Palette.background),
                        )
                    }
                }
            },
        ) { padding ->
            Box(modifier = Modifier.fillMaxSize().padding(paddingValues = padding)) {
                when (GestureTab.entries[selected]) {
                    GestureTab.TAP -> TapScreen(viewModel = tapViewModel)
                    GestureTab.SWIPE -> SwipeScreen()
                    GestureTab.DRAG -> DragScreen(viewModel = dragViewModel)
                    GestureTab.HOLD -> HoldScreen(viewModel = holdViewModel)
                    GestureTab.ZOOM -> ZoomScreen(viewModel = zoomViewModel)
                }
            }
        }
    }
}
