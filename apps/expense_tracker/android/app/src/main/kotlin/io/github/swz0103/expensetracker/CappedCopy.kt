package io.github.swz0103.expensetracker

import java.io.InputStream
import java.io.OutputStream

/** A chosen file is larger than the app takes ([CappedCopy]). */
class FileTooLarge(val maxBytes: Long) : Exception("The chosen file is over $maxBytes bytes.")

/**
 * Copies a chosen file into the cache, but never more than the app would
 * take (review 56): a multi-GB video picked by mistake must not fill the
 * phone before the app can refuse it. The size a provider reports is
 * checked first, and the copy itself stops past the limit, since a
 * provider may not know the size or may report it wrongly.
 */
object CappedCopy {
    /** The error code `pickFile` answers with for [FileTooLarge]. */
    const val TOO_LARGE = "too-large"

    /** Throws [FileTooLarge] when [size], as reported, is over [maxBytes]. */
    fun checkSize(size: Long?, maxBytes: Long) {
        if (size != null && size > maxBytes) throw FileTooLarge(maxBytes)
    }

    /** Copies [input] to [output]; throws [FileTooLarge] once past [maxBytes]. */
    fun copy(input: InputStream, output: OutputStream, maxBytes: Long): Long {
        val buffer = ByteArray(64 * 1024)
        var total = 0L
        while (true) {
            val read = input.read(buffer)
            if (read < 0) return total
            total += read
            if (total > maxBytes) throw FileTooLarge(maxBytes)
            output.write(buffer, 0, read)
        }
    }
}
