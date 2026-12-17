package com.example.gestures.tap

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.gestures.Palette
import com.example.gestures.ScreenLayout
import com.example.gestures.pressScale

/** A heart button that counts likes. It shrinks while held and bounces on each tap. */
@Composable
fun TapScreen(viewModel: TapViewModel) {
    val interactions = remember { MutableInteractionSource() }
    val pressed by interactions.collectIsPressedAsState()
    val bounce = remember { Animatable(initialValue = 1f) }

    LaunchedEffect(key1 = viewModel.likes) {
        if (viewModel.likes > 0) {
            bounce.snapTo(targetValue = 1.25f)
            bounce.animateTo(targetValue = 1f, animationSpec = spring(dampingRatio = 0.35f, stiffness = Spring.StiffnessMediumLow))
        }
    }

    ScreenLayout(kicker = "Tap", title = "Tap the heart", hint = "Every tap adds a like.", tint = Palette.tap) {
        Column(
            modifier = Modifier.fillMaxSize(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(space = 20.dp, alignment = Alignment.CenterVertically),
        ) {
            Box(
                modifier = Modifier
                    .testTag(tag = "likeButton")
                    .pressScale(pressed = pressed)
                    .size(size = 168.dp)
                    .shadow(elevation = 18.dp, shape = CircleShape, ambientColor = Palette.tap, spotColor = Palette.tap)
                    .clip(shape = CircleShape)
                    .background(brush = Brush.verticalGradient(colors = listOf(Color(0xFFFF7A7E), Palette.tap)))
                    .clickable(interactionSource = interactions, indication = null) {
                        viewModel.like()
                    },
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = Icons.Filled.Favorite,
                    contentDescription = "Like",
                    tint = Color.White,
                    modifier = Modifier
                        .size(size = 76.dp)
                        .graphicsLayer {
                            scaleX = bounce.value
                            scaleY = bounce.value
                        },
                )
            }

            AnimatedContent(
                targetState = viewModel.likes,
                transitionSpec = {
                    (slideInVertically { height -> height } + fadeIn()) togetherWith (slideOutVertically { height -> -height } + fadeOut())
                },
                label = "likes",
            ) { likes ->
                Text(
                    text = if (likes == 1) "1 like" else "$likes likes",
                    color = Palette.ink,
                    fontSize = 22.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.testTag(tag = "likeCount"),
                )
            }
        }
    }
}
