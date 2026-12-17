package com.example.gestures

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pinch
import androidx.compose.ui.test.swipe
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.test.swipeUp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The portrait half of the test bed's journey (see `JourneyTest`), with Compose's own test APIs. Their touches go
 * straight to Compose's view, past the system's input dispatcher and the activity, so nothing outside the app sees
 * them, and neither does `TouchLog`.
 */
@RunWith(AndroidJUnit4::class)
class ComposeJourneyTest {
    @get:Rule
    val compose = createAndroidComposeRule<MainActivity>()

    @Test
    fun journey() {
        // Tap: like three times.
        for (tapNumber in 1..3) {
            this.compose.onNodeWithTag(testTag = "likeButton").performClick()
        }
        this.compose.onNodeWithText(text = "3 likes").assertIsDisplayed()

        // Swipe: up twice, down once.
        this.compose.onNodeWithText(text = "Swipe").performClick()
        this.compose.onNodeWithTag(testTag = "swatchList").performTouchInput { swipeUp(durationMillis = 500) }
        this.compose.onNodeWithTag(testTag = "swatchList").performTouchInput { swipeUp(durationMillis = 500) }
        this.compose.onNodeWithTag(testTag = "swatchList").performTouchInput { swipeDown(durationMillis = 500) }

        // Drag: the card straight up.
        this.compose.onNodeWithText(text = "Drag").performClick()
        this.compose.onNodeWithTag(testTag = "dragCard").performTouchInput {
            swipe(start = center, end = center - Offset(x = 0f, y = 180 * density), durationMillis = 1_500)
        }

        // Hold: long enough to pin.
        this.compose.onNodeWithText(text = "Hold").performClick()
        this.compose.onNodeWithTag(testTag = "holdButton").performTouchInput { longClick(durationMillis = 1_500) }
        this.compose.onNodeWithText(text = "Pinned").assertIsDisplayed()

        // Zoom: pinch out.
        this.compose.onNodeWithText(text = "Zoom").performClick()
        this.compose.onNodeWithTag(testTag = "zoomPicture").performTouchInput {
            pinch(
                start0 = center - Offset(x = 80f, y = 80f),
                end0 = center - Offset(x = 400f, y = 400f),
                start1 = center + Offset(x = 80f, y = 80f),
                end1 = center + Offset(x = 400f, y = 400f),
                durationMillis = 800,
            )
        }
        this.compose.onNodeWithText(text = "1.0×").assertDoesNotExist()
    }
}
