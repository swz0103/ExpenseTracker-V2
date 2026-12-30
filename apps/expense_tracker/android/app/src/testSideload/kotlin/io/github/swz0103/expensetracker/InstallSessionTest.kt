package io.github.swz0103.expensetracker

import android.content.pm.PackageInstaller
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

/** How an install handed to Android ended, and when the app hears of it. */
class InstallSessionTest {
    private class Asked : MethodChannel.Result {
        val answers = mutableListOf<Any?>()

        override fun success(result: Any?) {
            answers.add(result)
        }

        override fun error(code: String, message: String?, details: Any?) = error("not a failure")

        override fun notImplemented() = error("known")
    }

    @Before
    fun nothingWaits() {
        InstallEnds.forget()
        InstallEnds.ask(Asked())
        InstallEnds.begun(7)
    }

    @Test
    fun aDeveloperNotRegisteredIsToldFromAPersonWhoSaidNo() {
        val aborted = PackageInstaller.STATUS_FAILURE_ABORTED
        assertEquals("cancelled", installEnd(aborted, null))
        assertEquals("unchecked", installEnd(aborted, 0))
        assertEquals("unchecked", installEnd(aborted, 1))
        assertEquals("unverified", installEnd(aborted, 2))
    }

    @Test
    fun everyOtherEndHasItsWord() {
        assertEquals("blocked", installEnd(PackageInstaller.STATUS_FAILURE_BLOCKED, null))
        assertEquals("noSpace", installEnd(PackageInstaller.STATUS_FAILURE_STORAGE, null))
        for (status in listOf(1, 4, 5, 7, 8, 99)) assertEquals("failed", installEnd(status, null))
    }

    @Test
    fun anEndIsHeardOnceWhetherAskedBeforeItOrAfter() {
        val before = Asked()
        InstallEnds.ask(before)
        assertEquals(emptyList<Any?>(), before.answers)
        InstallEnds.told(7, "unverified")
        assertEquals(listOf<Any?>("unverified"), before.answers)

        InstallEnds.told(7, "cancelled")
        val after = Asked()
        InstallEnds.ask(after)
        assertEquals(listOf<Any?>("cancelled"), after.answers)
        val again = Asked()
        InstallEnds.ask(again)
        assertEquals(emptyList<Any?>(), again.answers)
    }

    @Test
    fun aSessionThatFailedForNoKnownReasonHasTheFileOpenedNext() {
        InstallEnds.told(7, "unverified")
        assertEquals(false, InstallEnds.opensFile)
        InstallEnds.told(7, "failed")
        assertEquals(true, InstallEnds.opensFile)
        InstallEnds.told(7, "cancelled")
        assertEquals(false, InstallEnds.opensFile)
    }

    @Test
    fun theEndOfASessionBeforeIsNotThisOnes() {
        val asked = Asked()
        InstallEnds.ask(asked)
        InstallEnds.told(6, "cancelled")
        assertEquals(emptyList<Any?>(), asked.answers)
    }

    @Test
    fun aQuestionAskedAgainEndsTheOneBefore() {
        val first = Asked()
        val second = Asked()
        InstallEnds.ask(first)
        InstallEnds.ask(second)
        assertEquals(listOf<Any?>(null), first.answers)
        InstallEnds.told(7, "failed")
        assertEquals(listOf<Any?>(null), first.answers)
        assertEquals(listOf<Any?>("failed"), second.answers)
    }
}
