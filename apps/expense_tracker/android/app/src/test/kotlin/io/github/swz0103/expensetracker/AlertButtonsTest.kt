package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** What a notification's buttons write into the ledger's inbox. */
class AlertButtonsTest {
    @Test
    fun eachItemIsBookedOnItsOwnDay() {
        assertEquals(
            listOf(
                """{"kind":"confirm","recurring":"rent","day":"2026-11-20"}""",
                """{"kind":"confirm","recurring":"gym_2","day":"2026-11-22"}""",
            ),
            AlertButtons.bookings("rent,gym_2", "2026-11-20,2026-11-22"),
        )
        // One, as an earlier version kept it.
        assertEquals(
            listOf("""{"kind":"confirm","recurring":"r1","day":"2026-10-05"}"""),
            AlertButtons.bookings("r1", "2026-10-05"),
        )
    }

    @Test
    fun whatDoesNotReadBooksNothing() {
        assertNull(AlertButtons.bookings("rent,gym", "2026-11-20"))
        assertNull(AlertButtons.bookings("", ""))
        assertNull(AlertButtons.bookings("rent,", "2026-11-20,2026-11-20"))
        assertNull(AlertButtons.bookings("rent", "20 Nov"))
        assertNull(AlertButtons.bookings("a\"b", "2026-11-20"))
    }

    @Test
    fun anEntryIsRecordedAgainOnTheDay() {
        assertEquals(
            """{"kind":"again","entry":"3f2c-e1","day":"2026-11-23"}""",
            AlertButtons.recording("3f2c-e1", "2026-11-23"),
        )
        assertNull(AlertButtons.recording("", "2026-11-23"))
        assertNull(AlertButtons.recording("a\"b", "2026-11-23"))
        assertNull(AlertButtons.recording("e1", "today"))
    }

    @Test
    fun whatIsRecordedGoesWithTheNextPlan() {
        assertTrue(Reminders.clears(AlertButtons.DONE_TAG, setOf("due:2026-11-24")))
    }

    @Test
    fun noOtherAppCanPressTheButtons() {
        val manifest = File("src/main/AndroidManifest.xml").readText()
        for (name in listOf("ConfirmReceiver", "RecordReceiver", "UndoReceiver")) {
            val receiver = manifest.substringAfter("android:name=\".$name\"").substringBefore(">")
            assertTrue(name, receiver.contains("android:exported=\"false\""))
        }
    }
}
