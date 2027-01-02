package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The folder's backups are told apart by headers read once:
 * a run opens the copy it wrote, and any file new or changed
 * since the last, not every backup kept.
 */
class FolderMarksTest {
    private val day = 86_400_000L

    private val plan = BackupPlan.Handed(
        keepDays = 7,
        keepWeeks = 4,
        keepMonths = 6,
        daily = day,
        weekly = 604_800_000L,
        drive = day,
        phoneName = "記帳本-abc123-20261028-1104.etbk",
        phonePrefix = "記帳本-abc123-",
        suffix = ".etbk",
        driveFolder = "記帳本備份",
        readable = setOf(3, 4, 5),
    )

    /**
     * A phone folder: each file's header and last change; [opens] counts
     * what a run opens through the provider, as the job does it: the list
     * once, a file read in three (its header's length, the header, the
     * walk to its end).
     */
    private class Folder {
        val files = LinkedHashMap<String, Triple<String, Long, Pair<Int, String?>?>>()
        var opens = 0
        var reads = 0

        /** Whether it lists all it holds. */
        var whole = true
        val stuck = mutableSetOf<String>()

        fun listed(): FolderMarks.Listed {
            opens++
            return FolderMarks.Listed(
                files.map { (id, f) -> BackupPlan.FolderBackup(id, f.first, null, f.second) },
                whole,
            )
        }

        fun markOf(id: String): Pair<Int, String?>? {
            opens += 3
            reads++
            return files[id]?.third
        }

        fun delete(id: String) {
            if (id in stuck) throw java.io.IOException("stuck")
            files.remove(id)
        }
    }

    /** Day [n] of a year of daily backups, as the folder names it and when it changed. */
    private fun name(n: Int): String {
        val calendar = java.util.Calendar.getInstance()
        calendar.clear()
        calendar.set(2026, 0, 1)
        calendar.add(java.util.Calendar.DAY_OF_MONTH, n)
        return "記帳本-abc123-%04d%02d%02d-0900.etbk".format(
            calendar.get(java.util.Calendar.YEAR),
            calendar.get(java.util.Calendar.MONTH) + 1,
            calendar.get(java.util.Calendar.DAY_OF_MONTH),
        )
    }

    /** A run on day [n]: the copy of revision [n] written and read back, then the folder pruned. */
    private fun run(folder: Folder, n: Int, kept: FolderMarks.Kept?, folderId: String = "f1"): FolderMarks.Kept {
        folder.files["d$n"] = Triple(name(n), 1_000L + n, n to "k1")
        BackupPlan.readBack("d$n", n to "k1", folder::markOf, folder::delete)
        return FolderMarks.prune(
            "d$n",
            n to "k1",
            plan,
            folderId,
            kept,
            listed = folder::listed,
            markOf = folder::markOf,
            delete = folder::delete,
        )
    }

    @Test
    fun aRunReadsOnlyTheCopyItWroteAndWhatIsNew() {
        val folder = Folder()
        var kept: FolderMarks.Kept? = null
        // A year of daily runs, as before this change: every header read.
        for (n in 0 until 365) kept = run(folder, n, kept = null)
        // 7 days, 4 weeks and 6 months, some the same backup: 14 here, 17
        // at most.
        val others = folder.files.size
        assertTrue(others in 14..17)
        folder.opens = 0
        folder.reads = 0
        run(folder, 365, kept = null)
        // The list, the copy read back, and each of the others: 1 + 3 + 3 × 14.
        assertEquals(4 + 3 * others, folder.opens)

        // With what the last run kept: the list and the copy read back.
        kept = null
        for (n in 366 until 370) kept = run(folder, n, kept)
        folder.opens = 0
        folder.reads = 0
        val next = run(folder, 370, kept)
        assertEquals(1, folder.reads)
        assertEquals(4, folder.opens)
        assertEquals(folder.files.keys, next.files.keys)
    }

    @Test
    fun whatIsLetGoIsTheSameAsWhenEveryHeaderIsRead() {
        val read = Folder()
        val held = Folder()
        var kept: FolderMarks.Kept? = null
        for (n in 0 until 400) {
            run(read, n, kept = null)
            kept = run(held, n, kept)
            assertEquals("day $n", read.files.keys, held.files.keys)
        }
    }

    @Test
    fun aFileChangedOrReplacedIsReadAgain() {
        val folder = Folder()
        var kept = run(folder, 0, null)
        kept = run(folder, 1, kept)
        // d0 replaced in place by another copy: its last change moves.
        folder.files["d0"] = Triple(name(0), 5_000L, 9 to "k2")
        folder.reads = 0
        kept = run(folder, 2, kept)
        // The copy written, and d0 again.
        assertEquals(2, folder.reads)
        assertEquals(FolderMarks.Known(5_000L, 9, "k2"), kept.files["d0"])
    }

    @Test
    fun anotherFolderOrOtherVersionsReadEveryHeaderAgain() {
        val folder = Folder()
        var kept = run(folder, 0, null)
        kept = run(folder, 1, kept)
        folder.reads = 0
        kept = run(folder, 2, kept, folderId = "f2")
        assertEquals(3, folder.reads)
        folder.reads = 0
        run(folder, 3, kept.copy(readable = setOf(3, 4, 5, 6)), folderId = "f2")
        assertEquals(4, folder.reads)
    }

    @Test
    fun anUnreadHeaderOrAFileWithNoLastChangeIsNeverKept() {
        val folder = Folder()
        folder.files["bad"] = Triple(name(-1), 10L, null)
        folder.files["nodate"] = Triple(name(-2), 0L, -2 to "k1")
        var kept = run(folder, 0, null)
        assertTrue("bad" !in kept.files && "nodate" !in kept.files)
        folder.reads = 0
        kept = run(folder, 1, kept)
        // Both again, and the copy written.
        assertEquals(3, folder.reads)
        // The unread one is never let go for it.
        assertTrue("bad" in folder.files)
    }

    @Test
    fun aListNotWholeLetsNothingGo() {
        val folder = Folder()
        for (n in 0 until 40) folder.files["d$n"] = Triple(name(n), 1_000L + n, n to "k1")
        folder.whole = false
        val kept = run(folder, 40, null)
        assertEquals(41, folder.files.size)
        // Nor does one that does not have the copy just written.
        folder.whole = true
        folder.files.remove("d40")
        FolderMarks.prune(
            "d40",
            40 to "k1",
            plan,
            "f1",
            kept,
            listed = folder::listed,
            markOf = folder::markOf,
            delete = folder::delete,
        )
        assertEquals(40, folder.files.size)
    }

    @Test
    fun oneThatCannotBeTakenAwayKeepsNoOtherAndIsTriedAgain() {
        val folder = Folder()
        for (n in 0 until 40) folder.files["d$n"] = Triple(name(n), 1_000L + n, n to "k1")
        folder.stuck.addAll(folder.files.keys)
        var kept = run(folder, 40, null)
        assertEquals(41, folder.files.size)
        folder.stuck.clear()
        folder.stuck.add("d1")
        kept = run(folder, 41, kept)
        assertTrue("d1" in folder.files && "d2" !in folder.files)
        folder.stuck.clear()
        run(folder, 42, kept)
        assertTrue("d1" !in folder.files)
    }
}
