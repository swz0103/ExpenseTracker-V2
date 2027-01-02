package io.github.swz0103.expensetracker

import java.io.InputStream
import java.security.MessageDigest

/** The SHA-256 a copy of a backup is held against, of what is read as it is read. */
internal object Sha256 {
    /** How much is read between two looks at whether the run was stopped (1 MiB). */
    private const val PIECE = 1024 * 1024

    /**
     * Reads [input] to its end, handing each piece to [take]; the SHA-256
     * of it all. A run [stopped] on the way ends with
     * [BackgroundWork.Stopped].
     */
    fun of(
        input: InputStream,
        stopped: () -> Boolean,
        take: (ByteArray, Int) -> Unit = { _, _ -> },
    ): ByteArray {
        val digest = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(PIECE)
        while (true) {
            if (stopped()) throw BackgroundWork.Stopped()
            val read = input.read(buffer)
            if (read < 0) return digest.digest()
            digest.update(buffer, 0, read)
            take(buffer, read)
        }
    }

    /** [sum] as Drive writes one (`sha256Checksum`): hex, lower case. */
    fun hex(sum: ByteArray): String = sum.joinToString("") { "%02x".format(it) }
}
