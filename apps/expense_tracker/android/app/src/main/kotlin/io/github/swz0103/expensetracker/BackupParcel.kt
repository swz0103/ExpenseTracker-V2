package io.github.swz0103.expensetracker

import java.io.ByteArrayInputStream
import java.io.File
import java.io.InputStream
import java.nio.ByteBuffer

/**
 * A backup as it is delivered: what the app left in the outbox ([base],
 * which only names its receipt photos), then each of [photos] from
 * [receipts], where the app keeps them already sealed, after its length in
 * 4 bytes (`BackupTarget.filesLater`, docs/architecture/backup-format.md).
 * A photo gone since, or no longer of the length the backup names, is an
 * empty frame: a restore passes it over.
 *
 * What is there is looked at once, here: a photo that goes while the
 * parcel is read fails that read, and the next run makes a parcel anew.
 */
internal class BackupParcel(
    private val base: File,
    photos: List<Photo> = emptyList(),
    receipts: File? = null,
) {
    /** A photo the backup names, and its length. */
    data class Photo(val name: String, val length: Long)

    private class Part(val length: Long, val open: () -> InputStream)

    private val parts: List<Part> = buildList {
        add(Part(base.length()) { base.inputStream() })
        for (photo in photos) {
            val file = File(receipts, photo.name)
            val there = photo.length <= Int.MAX_VALUE && file.length() == photo.length
            val prefix = ByteBuffer.allocate(PREFIX).putInt(if (there) photo.length.toInt() else 0).array()
            add(Part(prefix.size.toLong()) { ByteArrayInputStream(prefix) })
            if (there) add(Part(photo.length) { file.inputStream() })
        }
    }

    /** The name the app gave the backup. */
    val name: String get() = base.name

    /** How many bytes it is in all. */
    val size: Long = parts.sumOf { it.length }

    /** The parcel from its byte [from] on: whole parts before it are never read. */
    fun open(from: Long = 0): InputStream {
        var skip = from
        val left = parts.dropWhile { part ->
            (skip >= part.length).also { if (it) skip -= part.length }
        }
        return Joined(left.iterator()).also { ResumableUpload.skip(it, skip) }
    }

    /** [parts] one after another, one file open at a time. */
    private class Joined(private val parts: Iterator<Part>) : InputStream() {
        private var now: InputStream? = null

        override fun read(): Int {
            val one = ByteArray(1)
            return if (read(one, 0, 1) < 0) -1 else one[0].toInt() and 0xff
        }

        override fun read(buffer: ByteArray, offset: Int, count: Int): Int {
            if (count == 0) return 0
            while (true) {
                val input = now ?: if (parts.hasNext()) parts.next().open().also { now = it } else return -1
                val read = input.read(buffer, offset, count)
                if (read >= 0) return read
                close()
            }
        }

        override fun close() {
            now?.close()
            now = null
        }
    }

    companion object {
        /** The bytes a frame's length takes. */
        private const val PREFIX = 4
    }
}
