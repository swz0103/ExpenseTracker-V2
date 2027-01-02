package io.github.swz0103.expensetracker

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.fail
import org.junit.Test
import java.io.File
import java.io.FileNotFoundException
import java.io.OutputStream
import java.io.RandomAccessFile

/** A backup saved where the person chose, over a file already there or not. */
class FilesHandlerTest {
    /** As a provider that empties a file for "wt" alone writes [file]. */
    private fun provider(file: File): (String) -> OutputStream? = { mode ->
        val random = RandomAccessFile(file, "rw")
        if (mode == "wt") random.setLength(0)
        object : OutputStream() {
            override fun write(b: Int) = random.write(b)
            override fun close() = random.close()
        }
    }

    @Test
    fun aShorterBackupOverALongerOneLeavesNothingOfIt() {
        val file = File.createTempFile("export", ".bin")
        try {
            file.writeBytes(byteArrayOf(9, 9, 9, 9, 9))
            openEmptied(provider(file))!!.use { it.write(byteArrayOf(1, 2, 3)) }
            assertArrayEquals(byteArrayOf(1, 2, 3), file.readBytes())
        } finally {
            file.delete()
        }
    }

    @Test
    fun aPlaceThatDoesNotKnowTheModeIsOpenedWithTheOlderOne() {
        for (refused in listOf(
            FileNotFoundException("wt"),
            IllegalArgumentException("Bad mode: wt"),
            UnsupportedOperationException(),
        )) {
            val asked = mutableListOf<String>()
            val opened = openEmptied { mode ->
                asked += mode
                if (mode == "wt") throw refused
                "stream"
            }
            assertEquals("stream", opened)
            assertEquals(listOf("wt", "w"), asked)
        }
    }

    @Test
    fun aPlaceThatRefusesTheFileSaysSo() {
        val denied = SecurityException("no access")
        try {
            openEmptied<OutputStream> { throw denied }
            fail("opened")
        } catch (e: SecurityException) {
            assertSame(denied, e)
        }
        // One that opens nothing at all is told by the caller.
        assertNull(openEmptied<OutputStream> { null })
    }
}
