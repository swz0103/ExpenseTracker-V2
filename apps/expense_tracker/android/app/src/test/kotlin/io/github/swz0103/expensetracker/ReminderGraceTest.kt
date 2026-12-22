package io.github.swz0103.expensetracker

import io.github.swz0103.expensetracker.ReminderGrace.Step
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.util.TimeZone

/**
 * AND-02, AND-03: what becomes of a kept alert when the plan is armed
 * again (a restart, an update, a time zone or clock change, alarms on the
 * minute allowed) or its alarm goes off.
 */
class ReminderGraceTest {
    private val hour = 3_600_000L

    /** 09:00, the time of the alert in each case. */
    private val nine = 1_795_051_800_000L

    @Test
    fun anAlertStillToComeIsArmed() {
        assertEquals(Step.ARM, ReminderGrace.step(nine, 12 * hour, nine - 1, posted = false))
    }

    @Test
    fun anAlertMissedWithinItsGraceIsPostedAtOnce() {
        // Off at 08:30, on again at 09:40: 40 minutes late, within 7 days.
        val sevenDays = 7 * 24 * hour
        assertEquals(Step.POST_NOW, ReminderGrace.step(nine, sevenDays, nine + 40 * 60_000L, posted = false))
        // Exactly its grace late still counts.
        assertEquals(Step.POST_NOW, ReminderGrace.step(nine, 3 * hour, nine + 3 * hour, posted = false))
        // Its own time, when the clock reads it exactly.
        assertEquals(Step.POST_NOW, ReminderGrace.step(nine, 0, nine, posted = false))
    }

    @Test
    fun anAlertMissedLongerAgoThanItsGraceIsDropped() {
        // A nudge with 3 hours of grace, the phone back 3 hours and a
        // millisecond later.
        assertEquals(Step.DROP, ReminderGrace.step(nine, 3 * hour, nine + 3 * hour + 1, posted = false))
        // An alert of an earlier version has no grace.
        assertEquals(Step.DROP, ReminderGrace.step(nine, 0, nine + 1, posted = false))
    }

    @Test
    fun inTheQuietHoursAnAlertDueWaits() {
        assertEquals(Step.WAIT, ReminderGrace.step(nine, 12 * hour, nine + hour, posted = false, quiet = true))
        // Still to come, posted, or past its grace, it is as at any hour.
        assertEquals(Step.ARM, ReminderGrace.step(nine, 12 * hour, nine - 1, posted = false, quiet = true))
        assertEquals(Step.DONE, ReminderGrace.step(nine, 12 * hour, nine + hour, posted = true, quiet = true))
        assertEquals(Step.DROP, ReminderGrace.step(nine, hour, nine + hour + 1, posted = false, quiet = true))
    }

    @Test
    fun theQuietHoursEndAtTheNextMorning() {
        val taipei = TimeZone.getTimeZone("Asia/Taipei")
        fun at(day: Int, h: Int, m: Int = 0) = Reminders.wallClock(2026, 11, day, h, m, taipei)
        fun end(now: Long) = ReminderGrace.quietEnd(now, 22, 8, taipei)
        // From 22:00 to 8:00, midnight between.
        assertNull(end(at(19, 21, 59)))
        assertEquals(at(20, 8), end(at(19, 22)))
        assertEquals(at(20, 8), end(at(19, 23, 30)))
        assertEquals(at(20, 8), end(at(20, 0)))
        assertEquals(at(20, 8), end(at(20, 7, 59)))
        assertNull(end(at(20, 8)))
        assertNull(end(at(20, 12)))
        // Within one day, over a month's end, and with none.
        assertEquals(at(19, 15), ReminderGrace.quietEnd(at(19, 13, 20), 13, 15, taipei))
        assertNull(ReminderGrace.quietEnd(at(19, 15), 13, 15, taipei))
        assertEquals(Reminders.wallClock(2026, 12, 1, 8, 0, taipei), end(at(30, 23)))
        assertNull(ReminderGrace.quietEnd(at(19, 23), 0, 0, taipei))
    }

    @Test
    fun anAlertPostedIsNotPostedAgain() {
        assertEquals(Step.DONE, ReminderGrace.step(nine, 12 * hour, nine + hour, posted = true))
        assertEquals(Step.DONE, ReminderGrace.step(nine, 12 * hour, nine - hour, posted = true))
    }

    @Test
    fun thePostedAreForgottenOnceTheirAlertLeavesThePlan() {
        assertEquals(
            setOf("due|due:r:gym:2026-11-20|2026-11-20"),
            ReminderGrace.keptPosted(
                setOf("due|due:r:gym:2026-11-20|2026-11-20", "nudge|nudge|2026-11-19"),
                listOf("due|due:r:gym:2026-11-20|2026-11-20", "nudge|nudge|2026-11-24"),
            ),
        )
    }

    @Test
    fun thePlanIsArmedAgainOnEachBroadcastTheManifestLists() {
        assertEquals(
            setOf(
                "android.intent.action.BOOT_COMPLETED",
                "android.intent.action.MY_PACKAGE_REPLACED",
                "android.intent.action.TIMEZONE_CHANGED",
                "android.intent.action.TIME_SET",
                "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED",
            ),
            RestartReceiver.ACTIONS,
        )
        val manifest = File("src/main/AndroidManifest.xml").readText()
        val receiver = manifest.substringAfter("android:name=\".RestartReceiver\"").substringBefore("</receiver>")
        for (action in RestartReceiver.ACTIONS) {
            assertTrue(action, receiver.contains("<action android:name=\"$action\"/>"))
        }
    }

    @Test
    fun onlyTheSystemCanArmThePlanAgain() {
        // Review 21 finding 4: the actions are system broadcasts, which
        // reach a receiver no other app may call.
        val manifest = File("src/main/AndroidManifest.xml").readText()
        val receiver = manifest.substringAfter("android:name=\".RestartReceiver\"").substringBefore(">")
        assertTrue(receiver.contains("android:exported=\"false\""))
    }

    @Test
    fun anAlertThatCouldNotBePostedIsNotRememberedAsPosted() {
        // Review 21 finding 1: notifications off when it was due.
        var marked = 0
        assertFalse(ReminderGrace.postOnce(show = { false }, markPosted = { marked++ }))
        assertEquals(0, marked)
        // Armed again once notifications are on: posted, and remembered once.
        assertTrue(ReminderGrace.postOnce(show = { true }, markPosted = { marked++ }))
        assertEquals(1, marked)
    }
}
