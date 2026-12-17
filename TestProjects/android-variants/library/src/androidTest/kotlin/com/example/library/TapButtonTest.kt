package com.example.library

import androidx.test.espresso.Espresso.onView
import androidx.test.espresso.action.ViewActions.click
import androidx.test.espresso.matcher.ViewMatchers.withText
import androidx.test.ext.junit.rules.ActivityScenarioRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class TapButtonTest {
    @get:Rule
    val activity = ActivityScenarioRule(TapButtonActivity::class.java)

    @Test
    fun taps() {
        onView(withText("Taps: 0")).perform(click())
    }
}
