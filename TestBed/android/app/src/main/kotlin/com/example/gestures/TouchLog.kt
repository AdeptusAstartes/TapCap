package com.example.gestures

import android.os.SystemClock
import android.util.Log
import android.view.MotionEvent
import android.view.Surface

/**
 * Ground truth for TapCap's touch sources: in debug builds, logs every touch the app receives to logcat (tag
 * `TouchLog`), one line per finger per event, with batched moves logged from their historical samples:
 *
 *     touch phase=down id=0 x=640.0 y=1500.0 uptime=40.223000 wall=1797464860.075123 rotation=0
 *
 * `x`/`y` are display pixels as the screen is currently turned (`getRawX`/`getRawY`), and `rotation` is the
 * display's rotation in degrees. `uptime` is the event time (`SystemClock.uptimeMillis` clock, in seconds);
 * `wall` is the same moment on the wall clock. Read it with `adb logcat -v epoch -s TouchLog`.
 */
object TouchLog {
    private const val TAG = "TouchLog"

    fun log(event: MotionEvent, rotation: Int) {
        val degrees = when (rotation) {
            Surface.ROTATION_90 -> 90
            Surface.ROTATION_180 -> 180
            Surface.ROTATION_270 -> 270
            else -> 0
        }

        // The event times use the uptime clock; this puts them on the wall clock.
        val wallOffsetMillis = System.currentTimeMillis() - SystemClock.uptimeMillis()
        val masked = event.actionMasked

        // Raw (screen) positions of historical samples aren't available, so shift them by the event's own
        // window-to-screen offset.
        val dx = event.rawX - event.x
        val dy = event.rawY - event.y

        if (masked == MotionEvent.ACTION_MOVE) {
            for (sample in 0 until event.historySize) {
                for (index in 0 until event.pointerCount) {
                    this.line(
                        phase = "move",
                        id = event.getPointerId(index),
                        x = event.getHistoricalX(index, sample) + dx,
                        y = event.getHistoricalY(index, sample) + dy,
                        uptimeMillis = event.getHistoricalEventTime(sample),
                        wallOffsetMillis = wallOffsetMillis,
                        degrees = degrees,
                    )
                }
            }
        }

        for (index in 0 until event.pointerCount) {
            // On a pointer down or up, only the finger that changed gets that phase; the others just moved.
            val phase = when (masked) {
                MotionEvent.ACTION_DOWN -> "down"
                MotionEvent.ACTION_UP -> "up"
                MotionEvent.ACTION_CANCEL -> "cancel"
                MotionEvent.ACTION_POINTER_DOWN -> if (index == event.actionIndex) "down" else "move"
                MotionEvent.ACTION_POINTER_UP -> if (index == event.actionIndex) "up" else "move"
                else -> "move"
            }
            this.line(
                phase = phase,
                id = event.getPointerId(index),
                x = event.getX(index) + dx,
                y = event.getY(index) + dy,
                uptimeMillis = event.eventTime,
                wallOffsetMillis = wallOffsetMillis,
                degrees = degrees,
            )
        }
    }

    private fun line(phase: String, id: Int, x: Float, y: Float, uptimeMillis: Long, wallOffsetMillis: Long, degrees: Int) {
        Log.d(
            TAG,
            "touch phase=%s id=%d x=%.1f y=%.1f uptime=%.6f wall=%.6f rotation=%d".format(
                phase, id, x, y, uptimeMillis / 1000.0, (uptimeMillis + wallOffsetMillis) / 1000.0, degrees,
            ),
        )
    }
}
