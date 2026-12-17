package com.example.gestures.hold

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material.icons.outlined.PushPin
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.gestures.Palette
import com.example.gestures.ScreenLayout
import com.example.gestures.pressScale
import kotlinx.coroutines.withTimeoutOrNull

/** A round button whose ring fills while it's held; a long enough hold pins (or unpins) it. */
@Composable
fun HoldScreen(viewModel: HoldViewModel) {
    val pinned = viewModel.isPinned
    val progress by animateFloatAsState(
        targetValue = if (viewModel.isPressing) 1f else 0f,
        animationSpec = if (viewModel.isPressing) tween(durationMillis = HoldViewModel.HOLD_MILLIS.toInt(), easing = LinearEasing) else tween(durationMillis = 200),
        label = "ring",
    )
    val label = viewModel.stateText

    ScreenLayout(kicker = "Hold", title = "Hold to pin", hint = "Keep your finger down until the ring fills.", tint = Palette.hold) {
        Column(
            modifier = Modifier.fillMaxSize(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(space = 20.dp, alignment = Alignment.CenterVertically),
        ) {
            Box(
                modifier = Modifier
                    .testTag(tag = "holdButton")
                    .semantics {
                        contentDescription = label
                    }
                    .pressScale(pressed = viewModel.isPressing, pressedScale = 0.94f)
                    .size(size = 184.dp)
                    .pointerInput(key1 = Unit) {
                        // Pin once the finger has stayed down for HOLD_MILLIS, then wait for it to lift.
                        awaitEachGesture {
                            awaitFirstDown()
                            viewModel.press(pressing = true)
                            val lifted = withTimeoutOrNull(timeMillis = HoldViewModel.HOLD_MILLIS) {
                                waitForUpOrCancellation()
                            }
                            if (lifted == null) {
                                viewModel.toggle()
                                waitForUpOrCancellation()
                            }

                            viewModel.press(pressing = false)
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                Canvas(modifier = Modifier.fillMaxSize()) {
                    val stroke = 10.dp.toPx()
                    drawCircle(color = Palette.hold.copy(alpha = 0.18f), radius = (this.size.minDimension - stroke) / 2, style = Stroke(width = stroke))
                    drawArc(
                        color = Palette.hold,
                        startAngle = -90f,
                        sweepAngle = 360f * progress,
                        useCenter = false,
                        topLeft = Offset(x = stroke / 2, y = stroke / 2),
                        size = Size(width = this.size.width - stroke, height = this.size.height - stroke),
                        style = Stroke(width = stroke, cap = StrokeCap.Round),
                    )
                }

                Box(
                    modifier = Modifier
                        .padding(all = 18.dp)
                        .fillMaxSize()
                        .shadow(elevation = 12.dp, shape = CircleShape, spotColor = Palette.hold)
                        .clip(shape = CircleShape)
                        .background(
                            brush = if (pinned) {
                                Brush.verticalGradient(colors = listOf(Color(0xFFFBBF24), Palette.hold))
                            } else {
                                Brush.verticalGradient(colors = listOf(Palette.surface, Palette.surface))
                            },
                        ),
                    contentAlignment = Alignment.Center,
                ) {
                    Crossfade(targetState = pinned, label = "pin") { isPinned ->
                        Icon(
                            imageVector = if (isPinned) Icons.Filled.PushPin else Icons.Outlined.PushPin,
                            contentDescription = null,
                            tint = if (isPinned) Color.White else Palette.hold,
                            modifier = Modifier.size(size = 60.dp),
                        )
                    }
                }
            }

            Text(
                text = label,
                color = Palette.ink,
                fontSize = 22.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.testTag(tag = "holdState"),
            )
        }
    }
}
