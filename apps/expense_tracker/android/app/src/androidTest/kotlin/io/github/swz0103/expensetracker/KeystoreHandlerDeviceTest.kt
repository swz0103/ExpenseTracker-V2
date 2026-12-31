package io.github.swz0103.expensetracker

import android.content.Intent
import androidx.fragment.app.FragmentActivity
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The fingerprint asked for with the app off the screen, on a real
 * activity: Android shows no prompt then and never says so, so the
 * handler must answer by itself, or the lock screen waits for good.
 *
 * Without ActivityScenario: the version integration_test pins registers a
 * receiver in a way Android 14 refuses.
 */
@RunWith(AndroidJUnit4::class)
class KeystoreHandlerDeviceTest {
    private val phone = InstrumentationRegistry.getInstrumentation()

    private class Answers : MethodChannel.Result {
        val given = mutableListOf<String>()

        override fun success(result: Any?) {
            given += "success"
        }

        override fun error(code: String, message: String?, details: Any?) {
            given += code
        }

        override fun notImplemented() {
            given += "notImplemented"
        }
    }

    /** What [read] says, asked where the screen lives. */
    private fun <T> onMain(read: () -> T): T {
        var said: Result<T>? = null
        phone.runOnMainSync { said = runCatching(read) }
        return said!!.getOrThrow()
    }

    private fun offTheScreen(activity: FragmentActivity): Boolean {
        val until = System.currentTimeMillis() + 10_000
        while (System.currentTimeMillis() < until) {
            if (onMain { activity.supportFragmentManager.isStateSaved }) return true
            Thread.sleep(50)
        }
        return false
    }

    @Test
    fun offTheScreenTheFingerprintIsAnsweredAtOnce() {
        val words = mapOf("title" to "Unlock", "password" to "Password")
        val blob = mapOf("data" to ByteArray(40), "context" to ByteArray(4))
        val activity =
            phone.startActivitySync(
                Intent(phone.targetContext, FragmentActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            ) as FragmentActivity
        try {
            onMain { activity.moveTaskToBack(true) }
            assertTrue("the app is off the screen", offTheScreen(activity))
            for (method in listOf("wrap", "unwrap")) {
                val answers = Answers()
                onMain { KeystoreHandler(activity).handle(MethodCall(method, blob + words), answers) }
                assertEquals(method, listOf(DeviceKeyBlob.INTERRUPTED), answers.given)
            }
        } finally {
            onMain { activity.finish() }
        }
    }
}
