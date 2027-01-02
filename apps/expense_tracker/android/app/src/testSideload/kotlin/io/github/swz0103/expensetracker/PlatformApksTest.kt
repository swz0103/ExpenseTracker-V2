package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * What Android is asked for to tell who signed a package. Its two flags:
 * GET_SIGNATURES is 0x40, GET_SIGNING_CERTIFICATES (Android 9) 0x08000000.
 */
class PlatformApksTest {
    @Test
    fun anApkFileIsAskedForWithBothFlagsFromAndroid9() {
        // Android 9, 10 and the first 13 (28, 29, 33) read a file's
        // certificates only for the older flag; the newer names a key
        // passed on.
        for (sdk in 28..37) assertEquals(0x08000040, PlatformApks.flags(file = true, sdk = sdk))
    }

    @Test
    fun anInstalledPackageIsAskedForWithTheNewerAlone() {
        for (sdk in 28..37) assertEquals(0x08000000, PlatformApks.flags(file = false, sdk = sdk))
    }

    @Test
    fun beforeAndroid9ThereIsOnlyTheOlder() {
        for (sdk in 24..27) {
            assertEquals(0x40, PlatformApks.flags(file = true, sdk = sdk))
            assertEquals(0x40, PlatformApks.flags(file = false, sdk = sdk))
        }
    }
}
