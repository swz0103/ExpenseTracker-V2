package io.github.swz0103.expensetracker

/**
 * The revision and lineage each of this ledger's backups in the phone's
 * folder names in its header, as the background job read them, kept for
 * its next run (`marks` in the outbox's delivered.json; review 155,
 * R155-6). A backup's header never changes once written, so a file the
 * folder lists with the id and last change it had when read is not opened
 * again: only the one just written (read back, PRF-07) and any new or
 * changed since are. Each read costs two openings of a file through the
 * folder's provider (the header's length, then the header): with the
 * app's 7 days, 4 weeks and 6 months kept, a run opened about 36 files,
 * and now about 4.
 *
 * What is kept holds for one [Kept.folder] and one set of header versions
 * read ([Kept.readable]): another folder chosen, or an app that reads
 * other versions, reads every header again. A file whose provider gives
 * no last change (0) is read every time, as a replaced one could not be
 * told apart; and a header not read (null) is never kept, so it is tried
 * again, and never let go for it ([BackupPlan.beyond]).
 */
internal object FolderMarks {
    /** What a file's header named when the folder said it last changed at [modified]. */
    data class Known(val modified: Long, val revision: Int, val lineage: String?)

    /** The headers read in [folder] (its id) as of the versions [readable], by each file's id. */
    data class Kept(val folder: String, val readable: Set<Int>, val files: Map<String, Known>)

    /**
     * Keeps the copy just [written] when it reads back as [mark]
     * ([BackupPlan.readBack]), then lets go with [delete] of the folder's
     * backups of this ledger ([listed]: id, name and last change) those
     * [plan] does not keep ([BackupPlan.beyondKept]). Each is told apart
     * by its header: the written one's is [mark]; another's is what
     * [kept] holds of it while its id and last change are the same, and
     * otherwise read with [markOf]. Returns what to keep for the next run
     * in [folder]: the headers read of the files still listed.
     */
    fun prune(
        written: String,
        mark: Pair<Int, String?>,
        plan: BackupPlan.Handed,
        folder: String,
        kept: Kept?,
        listed: () -> List<BackupPlan.FolderBackup>,
        markOf: (String) -> Pair<Int, String?>?,
        delete: (String) -> Unit,
    ): Kept {
        BackupPlan.readBack(written, mark, markOf, delete)
        val known = kept?.takeIf { it.folder == folder && it.readable == plan.readable }?.files.orEmpty()
        val next = HashMap<String, Known>()
        val files = listed().filter { BackupPlan.isOurs(it.name, plan) }.map { file ->
            val held = known[file.id]?.takeIf { file.modified > 0 && it.modified == file.modified }
            val read = when {
                file.id == written -> mark
                held != null -> held.revision to held.lineage
                else -> markOf(file.id)
            }
            if (read != null && file.modified > 0) next[file.id] = Known(file.modified, read.first, read.second)
            file.copy(revision = read?.first, lineage = read?.second)
        }
        val gone = BackupPlan.beyondKept(files, plan, written)
        for (id in gone) {
            delete(id)
            next.remove(id)
        }
        return Kept(folder, plan.readable, next)
    }
}
