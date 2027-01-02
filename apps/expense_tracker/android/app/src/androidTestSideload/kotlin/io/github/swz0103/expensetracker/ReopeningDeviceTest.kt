package io.github.swz0103.expensetracker

import android.content.Intent
import android.os.Build
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** What this phone's Android says of who installed the app, and of opening it. */
@RunWith(AndroidJUnit4::class)
class ReopeningDeviceTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun anAppInstalledFromAComputerDidNotUpdateItself() {
        assertFalse(Reopening.installedItself(context))
    }

    @Test
    fun whatComesNextHasANameOfTheApps() {
        assertTrue(Reopening.expected(context, null) in setOf("opens", "tells", "closes"))
        // Turned off, it opens itself on no Android.
        assertNotEquals("opens", Reopening.expected(context, false))
    }

    @Test
    fun theAccessIsAskedForFromAndroid10Alone() {
        val needed = Build.VERSION.SDK_INT >= 29
        // Not given by installing: only the person can.
        assertEquals(if (needed) "missing" else "notNeeded", Reopening.access(context))
    }

    @Test
    fun theAppIsOpenedAsItsIconOpensIt() {
        val intent = context.packageManager.getLaunchIntentForPackage(context.packageName)!!
        assertEquals(MainActivity::class.java.name, intent.component!!.className)
        assertEquals(Intent.ACTION_MAIN, intent.action)
        assertTrue(intent.flags and Intent.FLAG_ACTIVITY_NEW_TASK != 0)
    }
}
