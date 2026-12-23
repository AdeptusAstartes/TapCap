package com.example.gestures

import androidx.test.espresso.Espresso.onView
import androidx.test.espresso.action.ViewActions.click
import androidx.test.espresso.action.ViewActions.longClick
import androidx.test.espresso.action.ViewActions.swipeUp
import androidx.test.espresso.matcher.ViewMatchers.isRoot
import androidx.test.ext.junit.rules.ActivityScenarioRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * A tap, a long press, and a swipe with Espresso, whose touches go through the system's input dispatcher. Espresso
 * can't find Compose's elements, so they're made on the whole screen, whose middle is the like button.
 */
@RunWith(AndroidJUnit4::class)
class EspressoTest {
    @get:Rule
    val activity = ActivityScenarioRule(MainActivity::class.java)

    @Test
    fun gestures() {
        onView(isRoot()).perform(click())
        onView(isRoot()).perform(longClick())
        onView(isRoot()).perform(swipeUp())
    }
}
