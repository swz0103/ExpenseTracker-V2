package io.github.swz0103.expensetracker

import java.io.EOFException
import java.io.InputStream

/**
 * A backup's frames, walked without its keys
 * (docs/architecture/backup-format.md): after the mark it starts with,
 * each says how long it is and then comes. A copy cut short ends inside a
 * frame, or before the spare header, and so is told from a whole one.
 */
internal object BackupFrames {
    /**
     * Whether the backup [input] reads from its first byte is there to its
     * end: each frame as long as it says, the last ending where the file
     * does, and the header's spare copy among them in a version that
     * writes one. What the frames hold is not looked at: only the keys
     * tell that. A copy cut exactly where a photo begins passes, its book
     * whole.
     */
    fun whole(input: InputStream): Boolean {
        val length = BackupPlan.headerLength(FolderFiles.readUpTo(input, BackupPlan.HEAD_START)) ?: return false
        val header = FolderFiles.readUpTo(input, length)
        if (header.size < length) return false
        val version = BackupPlan.versionIn(String(header, Charsets.UTF_8)) ?: return false
        var frames = 1
        var spare = false
        while (true) {
            val said = FolderFiles.readUpTo(input, PREFIX)
            if (said.isEmpty()) break
            if (said.size < PREFIX) return false
            val size = said.fold(0L) { sum, byte -> (sum shl 8) or (byte.toLong() and 0xffL) }
            if (size == length.toLong() && !spare) {
                val frame = FolderFiles.readUpTo(input, length)
                if (frame.size < length) return false
                spare = frame.contentEquals(header)
            } else if (!passed(input, size)) {
                return false
            }
            frames++
        }
        return if (version >= SPARE_SINCE) spare else frames >= LEAST
    }

    /** Whether [input] had [size] more bytes, now behind it: the last is read, as a file can be skipped past its end. */
    private fun passed(input: InputStream, size: Long): Boolean {
        if (size == 0L) return true
        try {
            ResumableUpload.skip(input, size - 1)
        } catch (e: EOFException) {
            return false
        }
        return input.read() >= 0
    }

    /** The bytes a frame's length takes (`LedgerBackup`). */
    private const val PREFIX = 4

    /** The first version that ends its encrypted frames with the header's spare copy. */
    private const val SPARE_SINCE = 6

    /** The fewest frames of a backup from before then: its header and the one that counts the rest. */
    private const val LEAST = 2
}
