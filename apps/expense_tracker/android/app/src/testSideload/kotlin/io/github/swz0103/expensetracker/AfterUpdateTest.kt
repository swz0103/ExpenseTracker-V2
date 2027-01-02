package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** What the app does once it has updated itself. */
class AfterUpdateTest {
    private fun after(
        itself: Boolean = true,
        opened: Boolean = false,
        mayOpen: Boolean = true,
        free: Boolean = true,
        mayTell: Boolean = true,
    ) = afterUpdate(itself, opened, mayOpen, free, mayTell)

    @Test
    fun upToAndroid9ItOpensItselfUnlessTurnedOff() {
        for (sdk in 24..28) {
            for (overlays in listOf(true, false)) {
                assertTrue(mayOpenItself(sdk, wanted = null, overlays = overlays))
                assertTrue(mayOpenItself(sdk, wanted = true, overlays = overlays))
                assertFalse(mayOpenItself(sdk, wanted = false, overlays = overlays))
            }
        }
    }

    @Test
    fun fromAndroid10ItOpensItselfOnlyTurnedOnAndAllowed() {
        for (sdk in 29..37) {
            assertTrue(mayOpenItself(sdk, wanted = true, overlays = true))
            // Allowed once and taken away since, or never.
            assertFalse(mayOpenItself(sdk, wanted = true, overlays = false))
            // Turned off, or never on, with the permission still given.
            assertFalse(mayOpenItself(sdk, wanted = false, overlays = true))
            assertFalse(mayOpenItself(sdk, wanted = null, overlays = true))
        }
    }

    @Test
    fun itIsOpenedWhereItMayAndSaidElsewhere() {
        assertEquals(AfterUpdate.OPEN, after())
        assertEquals(AfterUpdate.TELL, after(mayOpen = false))
        // Notifications off: opening needs none, and there is nothing else.
        assertEquals(AfterUpdate.OPEN, after(mayTell = false))
        assertEquals(AfterUpdate.NOTHING, after(mayOpen = false, mayTell = false))
    }

    @Test
    fun itIsNotOpenedOverALockScreenOrACall() {
        assertEquals(AfterUpdate.TELL, after(free = false))
        assertEquals(AfterUpdate.NOTHING, after(free = false, mayTell = false))
    }

    @Test
    fun anotherInstallersUpdateAndAnAppAlreadyOpenAreLeftAlone() {
        for (mayOpen in listOf(true, false)) {
            for (free in listOf(true, false)) {
                for (mayTell in listOf(true, false)) {
                    assertEquals(AfterUpdate.NOTHING, afterUpdate(false, false, mayOpen, free, mayTell))
                    assertEquals(AfterUpdate.NOTHING, afterUpdate(true, true, mayOpen, free, mayTell))
                }
            }
        }
    }

    @Test
    fun theRemindersAndWidgetsComeFirstWhateverBecomesOfThem() {
        val work = File("src/main/kotlin/io/github/swz0103/expensetracker/Reminders.kt").readText()
            .substringAfter("class RestartReceiver").substringBefore("companion object")
        val steps = listOf("Reminders.scheduleKept(", "} finally {", "WidgetMidnight.arm(", "} finally {", "SelfUpdate.updated(")
        var at = 0
        for (step in steps) {
            at = work.indexOf(step, at)
            assertTrue(step, at >= 0)
            at += step.length
        }
        assertTrue(work.contains("if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) SelfUpdate.updated(context)"))
    }
}
