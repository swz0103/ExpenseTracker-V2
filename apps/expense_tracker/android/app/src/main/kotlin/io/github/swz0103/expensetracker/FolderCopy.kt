package io.github.swz0103.expensetracker

import java.io.InputStream
import java.io.OutputStream
import java.security.MessageDigest

/**
 * How a backup gets into the phone's folder: under a name of its own
 * ([PART]) until all of it is there and was read back as the bytes sent,
 * then renamed. A phone that stops the app on the way leaves a file no one
 * takes for a backup, which a later copy clears away ([left]). Kept apart
 * from Android's documents ([Folder]) so it is tested on its own.
 */
internal class FolderCopy<D>(private val folder: Folder<D>) {
    /** The folder's documents, as [FolderFiles] asks Android for them. */
    interface Folder<D> {
        /** A new empty file [name], which the folder may name apart. */
        fun create(name: String): D

        /** Whether the folder can give [document] another name. */
        fun renames(document: D): Boolean
        fun output(document: D): OutputStream
        fun input(document: D): InputStream

        /** [document] under [name], which the folder may name apart; it throws when it cannot. */
        fun rename(document: D, name: String): D
        fun delete(document: D)
    }

    /**
     * Writes what [backup] opens into the folder as [name], and reads it
     * back whole: [BackupPlan.CopyUnread] when it is not the same. A
     * folder that renames nothing takes it under [name] at once. However
     * it fails, [stopped] on the way ([BackgroundWork.Stopped]) among
     * them, the copy is taken away.
     */
    fun make(name: String, backup: () -> InputStream, stopped: () -> Boolean): D {
        var made = folder.create(name + PART)
        try {
            val renames = folder.renames(made)
            if (!renames) {
                folder.delete(made)
                made = folder.create(name)
            }
            val sent = folder.output(made).use { out ->
                val digest = backup().use { through(it, stopped) { buffer, read -> out.write(buffer, 0, read) } }
                FolderFiles.settle(out)
                digest
            }
            if (!folder.input(made).use { through(it, stopped) }.contentEquals(sent)) throw BackupPlan.CopyUnread()
            return if (renames) folder.rename(made, name) else made
        } catch (e: Exception) {
            // Half a backup is worse than none.
            throw FolderFiles.withCleanup(e) { folder.delete(made) }
        }
    }

    /** Reads [input] to its end, handing each piece to [take]; the SHA-256 of it all. */
    private fun through(
        input: InputStream,
        stopped: () -> Boolean,
        take: (ByteArray, Int) -> Unit = { _, _ -> },
    ): ByteArray {
        val digest = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(COPY_BUFFER)
        while (true) {
            if (stopped()) throw BackgroundWork.Stopped()
            val read = input.read(buffer)
            if (read < 0) return digest.digest()
            digest.update(buffer, 0, read)
            take(buffer, read)
        }
    }

    companion object {
        /** How much is copied between two looks at whether the run was stopped (1 MiB). */
        private const val COPY_BUFFER = 1024 * 1024

        /** What a copy's name ends with until it is whole: no backup's does. */
        const val PART = ".part"

        /**
         * How long a part is left alone (a day, in ms): another phone
         * writing into the same folder may still be at it.
         */
        const val PART_KEPT_MS = 24L * 60 * 60 * 1000

        /** Where a backup's name says when it was taken, after its ledger's mark (`BackupRules.phoneName`). */
        private val STAMP = Regex("\\d{8}-\\d{4}\\.\\w+$")

        /**
         * Whether the file [found], last changed at [modified], is what a
         * copy cut short left: a part of a backup of the ledger [name] is
         * of, older than [PART_KEPT_MS] at [now]. One whose folder gives
         * no time (0) is left.
         */
        fun left(found: String, modified: Long, name: String, now: Long): Boolean {
            val stamp = STAMP.find(name) ?: return false
            val ledger = name.substring(0, stamp.range.first)
            return ledger.isNotEmpty() && found.startsWith(ledger) && found.endsWith(PART) &&
                modified > 0 && now - modified > PART_KEPT_MS
        }
    }
}
