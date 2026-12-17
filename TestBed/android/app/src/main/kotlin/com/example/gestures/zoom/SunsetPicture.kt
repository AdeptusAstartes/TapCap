package com.example.gestures.zoom

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.unit.dp

/** A sunset over mountains, drawn in code so the app needs no image assets. Same shapes as the iOS app's. */
fun DrawScope.drawSunset() {
    val w = this.size.width
    val h = this.size.height

    // Sky.
    drawRect(
        brush = Brush.verticalGradient(
            colors = listOf(Color(0xFF312E81), Color(0xFF7C3AED), Color(0xFFF472B6), Color(0xFFFDBA74)),
            startY = 0f,
            endY = h * 0.75f,
        ),
    )

    // Stars.
    val stars = listOf(0.12f to 0.08f, 0.3f to 0.15f, 0.52f to 0.06f, 0.7f to 0.12f, 0.88f to 0.07f, 0.2f to 0.25f, 0.8f to 0.22f, 0.62f to 0.2f)
    for ((x, y) in stars) {
        drawCircle(color = Color.White.copy(alpha = 0.8f), radius = 2.dp.toPx(), center = Offset(x = x * w, y = y * h))
    }

    // Sun.
    val sunCenter = Offset(x = w * 0.5f, y = h * 0.4f)
    drawCircle(color = Color(0x4DFDE68A), radius = h * 0.19f, center = sunCenter)
    drawCircle(color = Color(0xFFFDE68A), radius = h * 0.14f, center = sunCenter)

    // Three mountain ranges, back to front.
    val ranges = listOf(
        Color(0xFF9D4EDD) to listOf(0f to 0.62f, 0.18f to 0.46f, 0.34f to 0.58f, 0.55f to 0.42f, 0.75f to 0.56f, 0.9f to 0.48f, 1f to 0.55f),
        Color(0xFF5B21B6) to listOf(0f to 0.72f, 0.22f to 0.56f, 0.4f to 0.68f, 0.62f to 0.54f, 0.82f to 0.7f, 1f to 0.6f),
        Color(0xFF2E1065) to listOf(0f to 0.84f, 0.25f to 0.7f, 0.5f to 0.82f, 0.72f to 0.68f, 1f to 0.8f),
    )
    for ((color, peaks) in ranges) {
        val path = Path()
        path.moveTo(x = 0f, y = h)
        for ((x, y) in peaks) {
            path.lineTo(x = x * w, y = y * h)
        }

        path.lineTo(x = w, y = h)
        path.close()
        drawPath(path = path, color = color)
    }
}
