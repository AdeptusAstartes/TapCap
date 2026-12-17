package com.example.gestures.drag

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.unit.dp
import com.example.gestures.Palette

/** The board's dot pattern. */
@Composable
fun DotGrid() {
    Canvas(modifier = Modifier.fillMaxSize()) {
        val spacing = 22.dp.toPx()
        val color = Palette.drag.copy(alpha = 0.18f)
        var y = spacing / 2
        while (y < this.size.height) {
            var x = spacing / 2
            while (x < this.size.width) {
                drawCircle(color = color, radius = 1.5.dp.toPx(), center = Offset(x = x, y = y))
                x += spacing
            }

            y += spacing
        }
    }
}
