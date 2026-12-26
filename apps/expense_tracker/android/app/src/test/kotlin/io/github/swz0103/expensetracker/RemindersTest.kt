package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test
import java.util.TimeZone

/** A reminder rings at its time on the phone's clock (Reminders.kt). */
class RemindersTest {
    private val taipei = TimeZone.getTimeZone("Asia/Taipei")
    private val utc = TimeZone.getTimeZone("UTC")

    @Test
    fun theMonthCountsFromOneAsTheAppWritesIt() {
        // 2026-11-19 09:30 in Taipei is 01:30 UTC.
        assertEquals(1_795_051_800_000L, Reminders.wallClock(2026, 11, 19, 9, 30, taipei))
    }

    @Test
    fun theSameTimeOnAnotherClockIsAnotherInstant() {
        val inTaipei = Reminders.wallClock(2026, 1, 1, 8, 0, taipei)
        val inUtc = Reminders.wallClock(2026, 1, 1, 8, 0, utc)
        assertEquals(8 * 60 * 60 * 1000L, inUtc - inTaipei)
    }

    @Test
    fun secondsAreLeftAtZero() {
        assertEquals(0L, Reminders.wallClock(2026, 3, 5, 7, 15, utc) % 60_000)
    }

    // Review 56 finding 2: a plan handed over takes away only reminders.
    @Test
    fun onlyRemindersNoLongerWantedAreTakenAway() {
        val wanted = setOf("due:kept")
        assertEquals(true, Reminders.clears("due:paid", wanted))
        assertEquals(true, Reminders.clears("nudge", wanted))
        assertEquals(true, Reminders.clears("budget:food", wanted))
        assertEquals(false, Reminders.clears("due:kept", wanted))
        // The sideload build's 「新版本」, the test notification, untagged.
        assertEquals(false, Reminders.clears("updates", emptySet()))
        assertEquals(false, Reminders.clears("test", emptySet()))
        assertEquals(false, Reminders.clears(null, emptySet()))
    }

    @Test
    fun theDailyNudgeIsAnsweredByATapOnTheWidgetThatDay() {
        val tap = WidgetTaps.nameOf("2026-12-26", 1_766_700_000_000L, "breakfast")
        val confirmed = InboxWriter.nameOf("2026-12-26", "netflix")
        assertEquals(true, Reminders.answered("nudge", "2026-12-26", listOf(confirmed, tap)))
        assertEquals(false, Reminders.answered("nudge", "2026-12-27", listOf(tap)))
        assertEquals(false, Reminders.answered("nudge", "2026-12-26", listOf(confirmed)))
        // Taken back again.
        assertEquals(false, Reminders.answered("nudge", "2026-12-26", emptyList()))
        assertEquals(false, Reminders.answered("due:netflix", "2026-12-26", listOf(tap)))
    }

    // Review 56 finding 1: the tap and 「確認入帳」 are keyed to the alert,
    // not to its slot, so a later alert in the same slot cannot rewrite them.
    @Test
    fun twoAlertsInTheSameSlotHaveTheirOwnIntents() {
        val a = ReminderAlarms.alertKey("due:netflix@2026-11-24", "due:netflix", "netflix", "2026-11-24")
        val b = ReminderAlarms.alertKey("due:gym@2026-11-25", "due:gym", "gym", "2026-11-25")
        assertNotEquals(
            ReminderAlarms.alertUri(ReminderAlarms.CONFIRM, a),
            ReminderAlarms.alertUri(ReminderAlarms.CONFIRM, b),
        )
        assertNotEquals(
            ReminderAlarms.alertUri(ReminderAlarms.TAP, a),
            ReminderAlarms.alertUri(ReminderAlarms.TAP, b),
        )
        // The same item on another day is another alert.
        assertNotEquals(
            ReminderAlarms.alertKey("", "due:netflix", "netflix", "2026-11-24"),
            ReminderAlarms.alertKey("", "due:netflix", "netflix", "2026-12-24"),
        )
    }

    // Review 60: names that hold the separator, or move it between them,
    // still make another key.
    @Test
    fun alertKeysAreApartWhateverTheNamesHold() {
        val keys = listOf(
            ReminderAlarms.alertKey("a|", "b", "", ""),
            ReminderAlarms.alertKey("a", "|b", "", ""),
            ReminderAlarms.alertKey("a||b", "", "", ""),
            ReminderAlarms.alertKey("a", "", "", "||b"),
            ReminderAlarms.alertKey("1:a", "", "", ""),
            ReminderAlarms.alertKey("", "1:a", "", ""),
            ReminderAlarms.alertKey("ab", "", "", ""),
            ReminderAlarms.alertKey("a", "b", "", ""),
        )
        assertEquals(keys.size, keys.toSet().size)
    }

    @Test
    fun theSameAlertKeepsItsIntentsWhereverItStands() {
        val key = ReminderAlarms.alertKey("due:netflix@2026-11-24", "due:netflix", "netflix", "2026-11-24")
        assertEquals(
            ReminderAlarms.alertUri(ReminderAlarms.CONFIRM, key),
            ReminderAlarms.alertUri(ReminderAlarms.CONFIRM, key),
        )
        assertNotEquals(
            ReminderAlarms.alertUri(ReminderAlarms.TAP, key),
            ReminderAlarms.alertUri(ReminderAlarms.CONFIRM, key),
        )
    }

    @Test
    fun theAlertUriIsOneEncodedPathSegment() {
        val uri = ReminderAlarms.alertUri(ReminderAlarms.CONFIRM, "due:a/b@1|x|y|2026-11-25")
        assertEquals("expensetracker://alert/confirm", uri.substringBeforeLast('/'))
        assertEquals(false, uri.substringAfterLast('/').contains(':'))
    }
}
