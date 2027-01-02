package io.github.swz0103.expensetracker

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/** A copy has a backup's name only once it is whole. */
class FolderCopyTest {
    private val name = "記帳本-abc123-20261028-1104.etbk"
    private val backup = ByteArray(3_000_000) { (it * 31).toByte() }

    /**
     * A folder in memory: names told apart as Android's do, and what each
     * file held at each byte written, for a phone that stops there.
     */
    private class Memory(
        var renames: Boolean = true,
        /** How many bytes of each file it keeps, whatever it says it took. */
        var keeps: Int = Int.MAX_VALUE,
    ) : FolderCopy.Folder<String> {
        val files = LinkedHashMap<String, ByteArray>()
        val namesWritten = mutableListOf<String>()

        private fun apart(name: String): String {
            if (name !in files) return name
            val dot = name.lastIndexOf('.')
            return generateSequence(1) { it + 1 }
                .map { "${name.substring(0, dot)} ($it)${name.substring(dot)}" }
                .first { it !in files }
        }

        override fun create(name: String): String = apart(name).also { files[it] = ByteArray(0) }

        override fun renames(document: String) = renames

        override fun output(document: String): OutputStream = object : ByteArrayOutputStream() {
            override fun write(b: ByteArray, off: Int, len: Int) {
                super.write(b, off, len)
                namesWritten.addAll(files.keys)
                files[document] = toByteArray().let { it.copyOf(minOf(it.size, keeps)) }
            }
        }

        override fun input(document: String): InputStream = ByteArrayInputStream(files.getValue(document))

        override fun rename(document: String, name: String): String {
            val bytes = files.remove(document)!!
            return apart(name).also { files[it] = bytes }
        }

        override fun delete(document: String) {
            files.remove(document) ?: throw IOException("gone")
        }
    }

    private fun Memory.copy(stopped: () -> Boolean = { false }) =
        FolderCopy(this).make(name, { ByteArrayInputStream(backup) }, stopped)

    @Test
    fun itHasABackupsNameOnlyOnceItIsWhole() {
        val folder = Memory()
        assertEquals(name, folder.copy())
        assertArrayEquals(backup, folder.files.getValue(name))
        // Were the phone stopped at any write, only this was there.
        assertEquals(setOf("$name.part"), folder.namesWritten.toSet())
        assertFalse("$name.part".endsWith(".etbk"))
    }

    @Test
    fun aFolderThatKeepsOnlyAPartOfItIsSaidAndKeepsNothing() {
        for (renames in listOf(true, false)) {
            val folder = Memory(renames, keeps = 1_000)
            try {
                folder.copy()
                fail("a part taken for the backup")
            } catch (e: BackupPlan.CopyUnread) {
                assertTrue(folder.files.isEmpty())
            }
        }
    }

    @Test
    fun aNameAlreadyTakenIsToldApartAndTheOlderStays() {
        val folder = Memory()
        folder.files[name] = byteArrayOf(1)
        assertEquals("記帳本-abc123-20261028-1104 (1).etbk", folder.copy())
        assertArrayEquals(byteArrayOf(1), folder.files.getValue(name))
    }

    @Test
    fun aFolderThatRenamesNothingTakesItUnderItsNameAtOnce() {
        val folder = Memory(renames = false)
        assertEquals(name, folder.copy())
        assertEquals(listOf(name), folder.files.keys.toList())
    }

    @Test
    fun aCopyStoppedWhileWrittenOrReadBackLeavesNothing() {
        // 3 pieces written and the end, then the same read back.
        for (asked in 1..8) {
            val folder = Memory()
            var looks = 0
            try {
                folder.copy { ++looks == asked }
                fail("not stopped at look $asked")
            } catch (e: BackgroundWork.Stopped) {
                assertTrue("look $asked", folder.files.isEmpty())
            }
        }
    }

    @Test
    fun aRenameThatFailsIsSaidAndThePartTakenAway() {
        val folder = object : FolderCopy.Folder<String> by Memory() {
            var deleted = ""
            override fun rename(document: String, name: String): String = throw IOException("no")
            override fun delete(document: String) {
                deleted = document
            }
        }
        try {
            FolderCopy(folder).make(name, { ByteArrayInputStream(backup) }) { false }
            fail("renamed")
        } catch (e: IOException) {
            assertEquals("no", e.message)
            assertEquals("$name.part", folder.deleted)
        }
    }

    @Test
    fun onlyPartsOfThisLedgerHalfADayOldAreLeftovers() {
        val half = 12 * 60 * 60 * 1000L
        val now = 1_000 * half
        fun left(found: String, modified: Long) = FolderCopy.left(found, modified, name, now)
        assertTrue(left("記帳本-abc123-20261027-1104.etbk.part", now - half - 1))
        assertTrue(left("記帳本-abc123-20261027-1104.etbk (1).part", now - half - 1))
        // Another phone may still be writing it.
        assertFalse(left("記帳本-abc123-20261027-1104.etbk.part", now - half))
        // Its age is not known, or noted by a clock set wrong.
        assertFalse(left("記帳本-abc123-20261027-1104.etbk.part", 0))
        assertFalse(left("記帳本-abc123-20261027-1104.etbk.part", now + half))
        // A backup, another ledger's, another app's.
        assertFalse(left("記帳本-abc123-20261027-1104.etbk", now - 9 * half))
        assertFalse(left("記帳本-zzz999-20261027-1104.etbk.part", now - 9 * half))
        assertFalse(left("film.part", now - 9 * half))
        assertFalse(FolderCopy.left("film.part", now - 9 * half, "backup.etbk", now))
    }
}
