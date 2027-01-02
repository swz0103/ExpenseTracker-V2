package io.github.swz0103.expensetracker

import android.content.Intent
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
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
        assertTrue(Reopening.expected(context) in setOf("opens", "tells", "closes"))
    }

    @Test
    fun theAppIsOpenedAsItsIconOpensIt() {
        val intent = context.packageManager.getLaunchIntentForPackage(context.packageName)!!
        assertEquals(MainActivity::class.java.name, intent.component!!.className)
        assertEquals(Intent.ACTION_MAIN, intent.action)
        assertTrue(intent.flags and Intent.FLAG_ACTIVITY_NEW_TASK != 0)
    }
}
