package com.example.gestures

import androidx.test.espresso.Espresso.onView
import androidx.test.espresso.action.ViewActions.click
import androidx.test.espresso.matcher.ViewMatchers.isRoot
import androidx.test.ext.junit.rules.ActivityScenarioRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Fails on purpose, for TapCap's test of a failed take: two taps on the like button, then a failure, like
 * `maestro/failing/likes-three.yaml`. Running all of the app's tests runs it too, and it fails.
 */
@RunWith(AndroidJUnit4::class)
class FailingTest {
    @get:Rule
    val activity = ActivityScenarioRule(MainActivity::class.java)

    @Test
    fun likesThree() {
        onView(isRoot()).perform(click())
        onView(isRoot()).perform(click())
        fail("Fails on purpose: two likes, not three")
    }
}
