package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Test

/** The window is hidden from screenshots unless the app plainly says not to. */
class LockWindowTest {
    @Test
    fun theWindowIsHiddenUntilTheAppSaysOtherwise() {
        // Nothing said yet, as when the activity is made.
        assertEquals(true, LockWindow.wanted(null))
        assertEquals(true, LockWindow.wanted(true))
    }

    @Test
    fun onlyAPlainNoShowsTheWindow() {
        assertEquals(false, LockWindow.wanted(false))
    }

    @Test
    fun belowAndroid13TheWindowIsSecuredWhileAway() {
        // SEC-07: with 禁止截圖 off, the recent apps list of Android 12 and
        // below could keep a picture of the ledger taken as the app left.
        assertEquals(true, LockWindow.secure(asked = false, away = true, sdk = 32))
        assertEquals(true, LockWindow.secure(asked = false, away = true, sdk = 24))
        // Back on the screen, screenshots are as the app asked.
        assertEquals(false, LockWindow.secure(asked = false, away = false, sdk = 32))
        // Android 13 and later keep no such picture (setRecentsScreenshotEnabled).
        assertEquals(false, LockWindow.secure(asked = false, away = true, sdk = 33))
        // What the app asked for is never lifted by being away or back.
        for (sdk in listOf(24, 32, 33, 35)) {
            for (away in listOf(true, false)) {
                assertEquals(true, LockWindow.secure(asked = true, away = away, sdk = sdk))
                assertEquals(true, LockWindow.secure(asked = null, away = away, sdk = sdk))
            }
        }
    }

    @Test
    fun theGuardFollowsTheAppsWordAndBeingAway() {
        val guard = WindowGuard(sdk = 30)
        assertEquals(true, guard.secure)
        guard.asked = false
        assertEquals(false, guard.secure)
        guard.away = true
        assertEquals(true, guard.secure)
        guard.away = false
        assertEquals(false, guard.secure)
    }

    @Test
    fun leavingIsToldEarlyAndTwiceThenBackLiftsIt() {
        // Review 133 LOW-4: onUserLeaveHint, then onPause, then onResume.
        val guard = WindowGuard(sdk = 30)
        guard.asked = false
        assertEquals(true, guard.leaving())
        assertEquals(true, guard.leaving())
        assertEquals(false, guard.back())
        // From Android 13 the list takes no picture: nothing changes.
        val later = WindowGuard(sdk = 33)
        later.asked = false
        assertEquals(false, later.leaving())
        assertEquals(false, later.back())
        // What the app asked for stays.
        later.asked = true
        assertEquals(true, later.back())
    }

    @Test
    fun uptimeNamesThisStartOfThePhone() {
        assertEquals(
            mapOf("boot" to "boot-12", "upMs" to 90_000L),
            LockWindow.uptime(12, 90_000L),
        )
    }

    @Test
    fun aPhoneThatDoesNotCountItsStartsGivesNoName() {
        assertEquals(
            mapOf<String, Any?>("boot" to null, "upMs" to 90_000L),
            LockWindow.uptime(-1, 90_000L),
        )
    }
}
