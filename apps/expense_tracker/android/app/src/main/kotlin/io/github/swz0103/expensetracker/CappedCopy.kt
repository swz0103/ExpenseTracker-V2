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
    fun copy(input: InputStream, output: OutputStream, maxBytes: Long): Long =
        capped(input, output, maxBytes) { FileTooLarge(maxBytes) }

    /** How much [capped] reads at a time. */
    const val PIECE = 64 * 1024

    /**
     * The one capped read of the app's native side (review 155, R155-8):
     * [input] to [output] a piece ([PIECE]) at a time, counted in bytes,
     * as the app counts its own caps; what [tooLarge] makes is thrown,
     * before writing it, once a piece would take it past [maxBytes].
     * Returns the bytes copied.
     */
    fun capped(input: InputStream, output: OutputStream, maxBytes: Long, tooLarge: () -> Exception): Long {
        val buffer = ByteArray(PIECE)
        var total = 0L
        while (true) {
            val read = input.read(buffer)
            if (read < 0) return total
            if (total + read > maxBytes) throw tooLarge()
            total += read
            output.write(buffer, 0, read)
        }
    }

    /**
     * All of a server's answer [input], or [AnswerTooLarge] once it is past
     * [maxBytes] (SEC-05): read a piece at a time, so an error page or a
     * proxy's answer of any size is never held whole by a background job.
     */
    fun answer(input: InputStream, maxBytes: Int): ByteArray {
        val out = java.io.ByteArrayOutputStream()
        capped(input, out, maxBytes.toLong()) { AnswerTooLarge(maxBytes) }
        return out.toByteArray()
    }
}

/** A server answered with more than a background job reads ([CappedCopy.answer]). */
class AnswerTooLarge(val maxBytes: Int) : java.io.IOException("The answer is over $maxBytes bytes.")
