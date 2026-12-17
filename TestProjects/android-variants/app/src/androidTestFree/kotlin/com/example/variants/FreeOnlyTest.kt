package com.example.variants

import androidx.test.espresso.Espresso.onView
import androidx.test.espresso.action.ViewActions.click
import androidx.test.espresso.assertion.ViewAssertions.matches
import androidx.test.espresso.matcher.ViewMatchers.withId
import androidx.test.espresso.matcher.ViewMatchers.withText
import androidx.test.ext.junit.rules.ActivityScenarioRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Only in the free app's tests. It has the same name as `EveryVariantTest`'s test. */
@RunWith(AndroidJUnit4::class)
class FreeOnlyTest {
    @get:Rule
    val activity = ActivityScenarioRule(MainActivity::class.java)

    @Test
    fun taps() {
        onView(withId(R.id.tapButton)).perform(click())
        onView(withId(R.id.tapButton)).check(matches(withText("Taps: 1")))
    }
}
