package io.github.swz0103.expensetracker

import java.io.ByteArrayInputStream
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** A copy of a backup cut short is told from a whole one, without the keys. */
class BackupFramesTest {
    /** The backup each released version wrote (test/fixtures/books), by version. */
    private val backups: Map<String, ByteArray> = run {
        val fixtures = System.getProperty("expensetracker.fixtures")
            ?: error("expensetracker.fixtures is not set: run the tests through Gradle.")
        File(fixtures, "books").listFiles { it -> it.isDirectory }!!
            .map { it.name to File(it, "backup.etbk") }
            .filter { it.second.exists() }
            .associate { (version, file) -> version to file.readBytes() }
    }

    private fun whole(bytes: ByteArray) = BackupFrames.whole(ByteArrayInputStream(bytes))

    @Test
    fun theBackupOfEveryVersionIsWhole() {
        assertTrue("0.17.0" in backups && "0.30.0" in backups)
        for ((version, bytes) in backups) assertTrue(version, whole(bytes))
    }

    /** Where each frame of [bytes] ends. */
    private fun ends(bytes: ByteArray): List<Int> = buildList {
        var at = 8
        while (at < bytes.size) {
            at += 4 + java.nio.ByteBuffer.wrap(bytes, at, 4).int
            add(at)
        }
    }

    @Test
    fun oneCutInsideAFrameIsNot() {
        for ((version, bytes) in backups) {
            val whole = ends(bytes).toSet()
            for (length in 0 until bytes.size) {
                if (length in whole) continue
                assertFalse("$version cut to $length", whole(bytes.copyOf(length)))
            }
        }
    }

    @Test
    fun oneCutBeforeTheSpareHeaderIsNotThoughItEndsWithAFrame() {
        // 0.30.0's: the header, its rows, the count, the spare header, a photo.
        val bytes = backups.getValue("0.30.0")
        val ends = ends(bytes)
        assertEquals(listOf(787, 3337, 3448, 4227, 4308), ends)
        assertFalse(whole(bytes.copyOf(787)))
        assertFalse(whole(bytes.copyOf(3337)))
        assertFalse(whole(bytes.copyOf(3448)))
        // Only its photo is missing: the book is whole.
        assertTrue(whole(bytes.copyOf(4227)))
    }

    @Test
    fun anythingMoreOrElseIsNot() {
        val bytes = backups.getValue("0.30.0")
        assertFalse(whole(bytes + byteArrayOf(1)))
        assertFalse(whole(bytes + byteArrayOf(0, 0, 0, 9, 1)))
        assertFalse(whole("not a backup".toByteArray()))
        // A photo gone when it was delivered is an empty frame.
        assertTrue(whole(bytes + byteArrayOf(0, 0, 0, 0)))
    }

    /** A file says it skipped bytes it does not have (`FileInputStream.skip`). */
    @Test
    fun aFileCutShortIsToldThoughItCanBeSkippedPastItsEnd() {
        val file = File.createTempFile("cut", ".etbk")
        try {
            val bytes = backups.getValue("0.30.0")
            file.writeBytes(bytes)
            assertTrue(file.inputStream().use(BackupFrames::whole))
            file.writeBytes(bytes.copyOf(bytes.size - 1))
            assertFalse(file.inputStream().use(BackupFrames::whole))
        } finally {
            file.delete()
        }
    }
}
