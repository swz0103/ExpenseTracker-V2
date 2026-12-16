package io.github.swz0103.expensetracker

import java.io.File
import java.io.FileOutputStream

/**
 * Writes [bytes] as they are (the file replaced), then waits until they
 * are on the disk: a copy renamed over a kept file right after is never
 * found empty or half written after a power cut (review 117, R117-5), as
 * the app's own `replaceFile` flushes before it renames.
 */
internal fun File.writeBytesSynced(bytes: ByteArray) {
    FileOutputStream(this).use { out ->
        out.write(bytes)
        out.fd.sync()
    }
}

/**
 * Replaces this file with [bytes] so that no reader finds it half written:
 * written to [beside] (a name in the same folder) and synced
 * ([writeBytesSynced]), then renamed over this file. True once this file
 * holds [bytes]. When the rename fails it is false, and when the writing
 * throws the error goes on; either way [beside] is deleted first, so a
 * failed replace leaves this file as it was and nothing beside it (review
 * 160, R160-5). The app's start still clears a copy a killed process left
 * (`clearReplaceLeftovers`, `LedgerInbox.clearHalfWritten`).
 */
internal fun File.replaceSynced(bytes: ByteArray, beside: File): Boolean {
    try {
        beside.writeBytesSynced(bytes)
        if (beside.renameTo(this)) return true
    } catch (e: Exception) {
        beside.delete()
        throw e
    }
    beside.delete()
    return false
}

/** [replaceSynced] with [text] as UTF-8, as [File.writeText] writes it. */
internal fun File.replaceSynced(text: String, beside: File): Boolean =
    replaceSynced(text.toByteArray(Charsets.UTF_8), beside)
