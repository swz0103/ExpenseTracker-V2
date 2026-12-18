package io.github.swz0103.expensetracker

import java.io.ByteArrayInputStream
import java.io.InputStream
import java.io.IOException
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/** Review 27 finding 1: only a backup's start is read to see its header. */
class FolderFilesTest {
    /** A stream that hands out at most [step] bytes per read, as some providers do. */
    private class Trickle(private val bytes: ByteArray, private val step: Int) : InputStream() {
        private var at = 0
        override fun read(): Int = if (at < bytes.size) bytes[at++].toInt() and 0xff else -1
        override fun read(b: ByteArray, off: Int, len: Int): Int {
            if (at >= bytes.size) return -1
            val n = minOf(len, step, bytes.size - at)
            System.arraycopy(bytes, at, b, off, n)
            at += n
            return n
        }
    }

    @Test
    fun readsUpToTheLimitAcrossShortReads() {
        val bytes = ByteArray(10) { it.toByte() }
        // 3 bytes a read: 3 + 3 + 1 to reach 7.
        assertArrayEquals(
            byteArrayOf(0, 1, 2, 3, 4, 5, 6),
            FolderFiles.readUpTo(Trickle(bytes, 3), 7),
        )
    }

    @Test
    fun aShorterFileGivesWhatItHas() {
        assertArrayEquals(
            byteArrayOf(1, 2, 3),
            FolderFiles.readUpTo(ByteArrayInputStream(byteArrayOf(1, 2, 3)), 256 * 1024),
        )
        assertArrayEquals(
            byteArrayOf(),
            FolderFiles.readUpTo(ByteArrayInputStream(byteArrayOf(1, 2, 3)), 0),
        )
    }

    /** Review 145 R145-1: asked for the 1 MiB most of a header, no buffer that large is made. */
    @Test
    fun asksInChunksNotTheWholeLimitAtOnce() {
        val bytes = ByteArray(200 * 1024) { it.toByte() }
        var largest = 0
        val stream = object : InputStream() {
            val inner = ByteArrayInputStream(bytes)
            override fun read(): Int = inner.read()
            override fun read(b: ByteArray, off: Int, len: Int): Int {
                largest = maxOf(largest, b.size)
                return inner.read(b, off, len)
            }
        }
        val read = FolderFiles.readUpTo(stream, 1024 * 1024 + 12)
        assertArrayEquals(bytes, read)
        assertTrue(largest <= FolderFiles.HEAD_CHUNK)
        assertArrayEquals(
            bytes.copyOf(70_000),
            FolderFiles.readUpTo(ByteArrayInputStream(bytes), 70_000),
        )
    }

    /** A write that fails keeps its own reason, even when taking the half file away fails too. */
    @Test
    fun aFailedCleanupDoesNotHideWhyTheWriteFailed() {
        val written = IOException("disk full")
        val revoked = SecurityException("permission revoked")
        val thrown = FolderFiles.withCleanup(written) { throw revoked }
        assertSame(written, thrown)
        assertEquals(listOf(revoked), thrown.suppressed.toList())
    }

    @Test
    fun theCleanupRuns() {
        var cleaned = false
        val failure = IOException("disk full")
        assertSame(failure, FolderFiles.withCleanup(failure) { cleaned = true })
        assertTrue(cleaned)
        assertEquals(0, failure.suppressed.size)
    }
}
