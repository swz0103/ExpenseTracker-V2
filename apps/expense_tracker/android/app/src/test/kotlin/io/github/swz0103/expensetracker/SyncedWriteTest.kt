package io.github.swz0103.expensetracker

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException

/** The one way a file is put in place beside and renamed over (review 160, R160-5). */
class SyncedWriteTest {
    @get:Rule
    val folder = TemporaryFolder()

    @Test
    fun aReplaceLeavesTheNewBytesAndNothingBeside() {
        val dir = folder.newFolder()
        val target = File(dir, "kept.json").apply { writeText("old") }
        val beside = File(dir, "kept.json.new")

        assertTrue(target.replaceSynced("new ✓", beside))

        assertEquals("new ✓", target.readText())
        assertFalse(beside.exists())
        assertEquals(listOf("kept.json"), dir.list()!!.toList())
    }

    @Test
    fun aFileNotThereYetIsMade() {
        val dir = folder.newFolder()
        val target = File(dir, "first.txt")
        val bytes = byteArrayOf(0, 1, 2, -1)

        assertTrue(target.replaceSynced(bytes, File(dir, "first.txt.worker.part")))

        assertArrayEquals(bytes, target.readBytes())
        assertEquals(listOf("first.txt"), dir.list()!!.toList())
    }

    @Test
    fun aCopyAnEarlierRunLeftIsWrittenOver() {
        val dir = folder.newFolder()
        val target = File(dir, "kept.json")
        val beside = File(dir, "kept.json.new").apply { writeText("half writ") }

        assertTrue(target.replaceSynced("whole", beside))

        assertEquals("whole", target.readText())
        assertFalse(beside.exists())
    }

    @Test
    fun aFailedRenameIsFalseKeepsTheFileAndClearsTheCopy() {
        val dir = folder.newFolder()
        // A folder that holds something: nothing can be renamed over it.
        val target = File(dir, "kept.json").apply { mkdir() }
        File(target, "inside").writeText("x")
        val beside = File(dir, "kept.json.new")

        assertFalse(target.replaceSynced("new", beside))

        assertFalse(beside.exists())
        assertTrue(target.isDirectory)
        assertEquals("x", File(target, "inside").readText())
        assertEquals(listOf("kept.json"), dir.list()!!.toList())
    }

    @Test
    fun aFailedWriteThrowsAndLeavesTheFileAsItWas() {
        val dir = folder.newFolder()
        val target = File(dir, "kept.json").apply { writeText("old") }
        // A folder where the copy goes: it cannot be opened to write.
        val beside = File(dir, "kept.json.new").apply { mkdir() }

        try {
            target.replaceSynced("new", beside)
            fail("The write should have failed.")
        } catch (e: IOException) {
            // Goes on to the caller (MarketWorker counts it as a cut).
        }

        assertEquals("old", target.readText())
    }

    /**
     * Every rename over a kept file goes through [replaceSynced]: no
     * writer keeps its own copy of the rule (BackupWorker, UploadSession,
     * InboxWriter and MarketWorker each had one).
     */
    @Test
    fun onlySyncedWriteRenames() {
        val sources = listOf(
            "src/main/kotlin/io/github/swz0103/expensetracker",
            "app/src/main/kotlin/io/github/swz0103/expensetracker",
        ).map(::File).first { it.isDirectory }
        val renaming = sources.walk()
            .filter { it.isFile && it.extension == "kt" }
            .filter { it.readText().contains(".renameTo(") }
            .map { it.name }
            .toList()
        assertEquals(listOf("SyncedWrite.kt"), renaming)
    }
}
