package com.example.gestures.zoom

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.gestures.Palette
import com.example.gestures.ScreenLayout

/** A drawn picture to pinch in and out of, with the zoom level on top. */
@Composable
fun ZoomScreen(viewModel: ZoomViewModel) {
    ScreenLayout(kicker = "Zoom", title = "Pinch the picture", hint = "Spread two fingers to zoom in.", tint = Palette.zoom) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .clip(shape = RoundedCornerShape(size = 28.dp))
                .testTag(tag = "zoomPicture")
                .pointerInput(key1 = Unit) {
                    detectTransformGestures { centroid, pan, zoom, rotation ->
                        viewModel.pinch(magnification = zoom)
                    }
                },
        ) {
            Canvas(
                modifier = Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        scaleX = viewModel.scale
                        scaleY = viewModel.scale
                    },
            ) {
                drawSunset()
            }

            Text(
                text = "%.1f×".format(viewModel.scale),
                color = Palette.ink,
                fontSize = 15.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier
                    .align(alignment = Alignment.TopEnd)
                    .padding(all = 14.dp)
                    .clip(shape = RoundedCornerShape(percent = 50))
                    .background(color = Palette.surface.copy(alpha = 0.85f))
                    .padding(horizontal = 12.dp, vertical = 6.dp)
                    .testTag(tag = "zoomScale"),
            )
        }
    }
}
