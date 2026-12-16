package io.github.swz0103.expensetracker

import java.io.File
import java.io.FileOutputStream

/**
 * Writes [text] as [File.writeText] does (UTF-8, the file replaced), then
 * waits until it is on the disk: a copy renamed over a kept file right
 * after is never found empty or half written after a power cut (review
 * 117, R117-5), as the app's own `replaceFile` flushes before it renames.
 */
internal fun File.writeTextSynced(text: String) = writeBytesSynced(text.toByteArray(Charsets.UTF_8))

/** Writes [bytes] as they are, the file replaced, then waits until they are on the disk ([writeTextSynced]). */
internal fun File.writeBytesSynced(bytes: ByteArray) {
    FileOutputStream(this).use { out ->
        out.write(bytes)
        out.fd.sync()
    }
}
