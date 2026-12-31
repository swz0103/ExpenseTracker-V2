package io.github.swz0103.expensetracker

import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The fingerprint asked for with the app off the screen, on a real
 * activity: Android shows no prompt then and never says so, so the
 * handler must answer by itself, or the lock screen waits for good.
 */
@RunWith(AndroidJUnit4::class)
class KeystoreHandlerDeviceTest {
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

    @Test
    fun offTheScreenTheFingerprintIsAnsweredAtOnce() {
        val words = mapOf("title" to "Unlock", "password" to "Password")
        val blob = mapOf("data" to ByteArray(40), "context" to ByteArray(4))
        ActivityScenario.launch(FragmentActivity::class.java).use { scenario ->
            lateinit var handler: KeystoreHandler
            scenario.onActivity { handler = KeystoreHandler(it) }
            scenario.moveToState(Lifecycle.State.CREATED)
            for (method in listOf("wrap", "unwrap")) {
                val answers = Answers()
                scenario.onActivity { handler.handle(MethodCall(method, blob + words), answers) }
                assertEquals(method, listOf(DeviceKeyBlob.INTERRUPTED), answers.given)
            }
        }
    }
}
