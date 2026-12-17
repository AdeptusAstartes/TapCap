package com.example.gestures.swipe

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.gestures.Palette
import com.example.gestures.ScreenLayout

/** A long list of color swatches to swipe through. */
@Composable
fun SwipeScreen() {
    ScreenLayout(kicker = "Swipe", title = "Swipe the list", hint = "Thirty colors, top to bottom.", tint = Palette.swipe) {
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .clip(shape = RoundedCornerShape(size = 20.dp))
                .testTag(tag = "swatchList"),
            verticalArrangement = Arrangement.spacedBy(space = 10.dp),
            contentPadding = PaddingValues(bottom = 16.dp),
        ) {
            items(items = Swatch.all, key = { swatch -> swatch.number }) { swatch ->
                SwatchRow(swatch = swatch)
            }
        }
    }
}

@Composable
private fun SwatchRow(swatch: Swatch) {
    val color = Color(0xFF000000 or swatch.hex)

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape = RoundedCornerShape(size = 20.dp))
            .background(color = Palette.surface)
            .padding(all = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(space = 14.dp),
    ) {
        Box(
            modifier = Modifier
                .size(size = 48.dp)
                .clip(shape = RoundedCornerShape(size = 12.dp))
                .background(brush = Brush.verticalGradient(colors = listOf(color.copy(alpha = 0.85f), color))),
        )

        Column(verticalArrangement = Arrangement.spacedBy(space = 2.dp)) {
            Text(text = swatch.name, color = Palette.ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            Text(text = "#%06X".format(swatch.hex), color = Palette.secondaryInk, fontSize = 15.sp, fontFamily = FontFamily.Monospace)
        }

        Spacer(modifier = Modifier.weight(weight = 1f))

        Text(text = "%02d".format(swatch.number), color = Palette.secondaryInk.copy(alpha = 0.6f), fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
    }
}
