package io.github.swz0103.expensetracker

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.io.RandomAccessFile

/**
 * Who signed an APK file, as this phone's Android reads it: what
 * [UpdateGate] goes by before a downloaded update is installed. The file is
 * a copy of the app's own APK, signed as the app running is.
 *
 * Android 9 and 10 read a file's signers in a way of their own, so this is
 * worth running on one of them (API 28 or 29) beside a newer one.
 */
@RunWith(AndroidJUnit4::class)
class PlatformApksDeviceTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val inspector = PlatformApks.inspector(context.packageManager)
    private val running = PlatformApks.facts(context.packageManager, context.packageName)!!

    /** The app running, were it one version older than the file. */
    private val older = running.copy(versionCode = running.versionCode - 1)
    private val apk = File(context.cacheDir, "signed-test.apk")

    @Before
    fun copyTheAppsOwnApk() {
        File(context.applicationInfo.sourceDir).copyTo(apk, overwrite = true)
    }

    @After
    fun removeTheCopy() {
        apk.delete()
    }

    private fun verdict(installed: PackageFacts) =
        UpdateGate(installed, inspector, Long.MAX_VALUE).check(apk, UpdateCheck.sha256(apk))

    @Test
    fun anApkFileSaysWhoSignedIt() {
        assertEquals(1, running.signers.size)
        assertEquals(running.signers, inspector.inspect(apk)?.signers)
    }

    @Test
    fun aNewerVersionSignedTheSameIsLetThrough() {
        assertEquals(UpdateVerdict.OK, verdict(older))
    }

    @Test
    fun aNewerVersionSignedWithAnotherKeyIsNot() {
        val another = older.copy(signers = setOf("0".repeat(64)), history = emptySet())
        assertEquals(UpdateVerdict.WRONG_SIGNER, verdict(another))
    }

    @Test
    fun anApkChangedSinceItWasSignedIsNot() {
        // One byte in the middle, its SHA-256 told as it is now: only the
        // signature still says so.
        RandomAccessFile(apk, "rw").use {
            val middle = it.length() / 2
            it.seek(middle)
            val byte = it.read()
            it.seek(middle)
            it.write(byte xor 0xff)
        }
        assertNotEquals(UpdateVerdict.OK, verdict(older))
    }
}
