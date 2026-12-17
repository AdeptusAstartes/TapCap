package com.example.gestures.drag

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PanToolAlt
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.gestures.Palette
import com.example.gestures.ScreenLayout
import kotlin.math.roundToInt

/** A card that follows the finger around a dotted board and stays where it's dropped. */
@Composable
fun DragScreen(viewModel: DragViewModel) {
    val density = LocalDensity.current
    val cardWidth = 150.dp
    val cardHeight = 104.dp
    val lift by animateFloatAsState(targetValue = if (viewModel.isDragging) 1.06f else 1f, label = "lift")

    ScreenLayout(kicker = "Drag", title = "Drag the card", hint = "It stays where you let go.", tint = Palette.drag) {
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxSize()
                .clip(shape = RoundedCornerShape(size = 28.dp))
                .background(color = Palette.surface),
            contentAlignment = Alignment.Center,
        ) {
            val limit = with(density) {
                Offset(
                    x = ((this@BoxWithConstraints.maxWidth - cardWidth) / 2 - 12.dp).toPx().coerceAtLeast(minimumValue = 0f),
                    y = ((this@BoxWithConstraints.maxHeight - cardHeight) / 2 - 12.dp).toPx().coerceAtLeast(minimumValue = 0f),
                )
            }

            DotGrid()

            Text(
                text = with(density) {
                    "x ${viewModel.offset.x.toDp().value.roundToInt()}  ·  y ${viewModel.offset.y.toDp().value.roundToInt()}"
                },
                color = Palette.secondaryInk,
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                fontFamily = FontFamily.Monospace,
                modifier = Modifier
                    .align(alignment = Alignment.BottomCenter)
                    .padding(bottom = 12.dp),
            )

            Column(
                modifier = Modifier
                    .offset {
                        IntOffset(x = viewModel.offset.x.roundToInt(), y = viewModel.offset.y.roundToInt())
                    }
                    .graphicsLayer {
                        scaleX = lift
                        scaleY = lift
                    }
                    .testTag(tag = "dragCard")
                    .size(width = cardWidth, height = cardHeight)
                    .shadow(elevation = if (viewModel.isDragging) 20.dp else 10.dp, shape = RoundedCornerShape(size = 22.dp), spotColor = Palette.drag)
                    .clip(shape = RoundedCornerShape(size = 22.dp))
                    .background(brush = Brush.verticalGradient(colors = listOf(Color(0xFF7C7FF5), Palette.drag)))
                    .pointerInput(key1 = limit) {
                        detectDragGestures(
                            onDragStart = { start ->
                                viewModel.begin()
                            },
                            onDragEnd = {
                                viewModel.end()
                            },
                            onDragCancel = {
                                viewModel.end()
                            },
                            onDrag = { change, delta ->
                                change.consume()
                                viewModel.move(delta = delta, limit = limit)
                            },
                        )
                    },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(space = 8.dp, alignment = Alignment.CenterVertically),
            ) {
                Icon(imageVector = Icons.Filled.PanToolAlt, contentDescription = null, tint = Color.White, modifier = Modifier.size(size = 32.dp))
                Text(text = "Drag me", color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}
