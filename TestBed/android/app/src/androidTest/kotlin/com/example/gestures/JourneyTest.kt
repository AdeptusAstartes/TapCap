package com.example.gestures

import android.content.Intent
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.Direction
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.UiObject2
import androidx.test.uiautomator.Until
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The test bed's journey: the same steps, in the same order, as `TestBed/maestro/journey.yaml` and the iOS
 * `JourneyUITests`. Maestro can't pinch, so its flow skips the two pinches.
 *
 * UiAutomator, not Compose's own test APIs: its touches go through the system's input dispatcher like a real
 * finger's (and Maestro's), so touch sources outside the app can see them.
 */
@RunWith(AndroidJUnit4::class)
class JourneyTest {
    private val device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())

    @Before
    fun launch() {
        this.device.setOrientationNatural()
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val intent = context.packageManager.getLaunchIntentForPackage(PACKAGE)!!
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        context.startActivity(intent)
        this.find(id = "likeButton")
    }

    @After
    fun restoreOrientation() {
        this.device.setOrientationNatural()
        this.device.unfreezeRotation()
    }

    @Test
    fun journey() {
        // Tap: like three times.
        for (tapNumber in 1..3) {
            this.find(id = "likeButton").click()
            this.waitForText(text = if (tapNumber == 1) "1 like" else "$tapNumber likes")
        }

        // Swipe: up twice, down once.
        this.tab(title = "Swipe")
        this.find(id = "swatchList").swipe(Direction.UP, 0.8f)
        this.find(id = "swatchList").swipe(Direction.UP, 0.8f)
        this.find(id = "swatchList").swipe(Direction.DOWN, 0.8f)

        // Drag: the card straight up.
        this.tab(title = "Drag")
        val card = this.find(id = "dragCard").visibleCenter
        val density = InstrumentationRegistry.getInstrumentation().targetContext.resources.displayMetrics.density
        val distance = (180 * density).toInt()
        this.device.drag(card.x, card.y, card.x, card.y - distance, 40)

        // Hold: long enough to pin.
        this.tab(title = "Hold")
        this.find(id = "holdButton").click(1_500L)
        this.waitForText(text = "Pinned")

        // Zoom: pinch out.
        this.tab(title = "Zoom")
        this.find(id = "zoomPicture").pinchOpen(0.8f)
        val zoomedIn = this.find(id = "zoomScale").text
        assertNotEquals("1.0×", zoomedIn)

        // Landscape: pinch back in, like twice more, swipe the list once.
        this.device.setOrientationLeft()
        this.device.waitForIdle()
        this.find(id = "zoomPicture").pinchClose(0.6f)
        assertNotEquals(zoomedIn, this.find(id = "zoomScale").text)
        this.tab(title = "Tap")
        this.find(id = "likeButton").click()
        this.waitForText(text = "4 likes")
        this.find(id = "likeButton").click()
        this.waitForText(text = "5 likes")
        this.tab(title = "Swipe")
        this.find(id = "swatchList").swipe(Direction.UP, 0.8f)

        this.device.setOrientationNatural()
    }

    private fun find(id: String): UiObject2 {
        return this.device.wait(Until.findObject(By.res(id)), TIMEOUT)
            ?: throw AssertionError("No element with ID $id")
    }

    private fun tab(title: String) {
        val tab = this.device.wait(Until.findObject(By.text(title)), TIMEOUT)
            ?: throw AssertionError("No tab titled $title")
        tab.click()
        this.device.waitForIdle()
    }

    private fun waitForText(text: String) {
        val found = this.device.wait(Until.findObject(By.text(text)), TIMEOUT)
        assertEquals(text, found?.text)
    }

    companion object {
        private const val PACKAGE = "com.example.gestures"
        private const val TIMEOUT = 5_000L
    }
}
