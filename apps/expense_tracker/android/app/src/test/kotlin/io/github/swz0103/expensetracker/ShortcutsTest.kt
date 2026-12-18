package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import java.io.File

/**
 * The long-press shortcuts open the build they belong to: their target
 * is the build's own application id, filled in by Gradle, never one
 * written out (the Google Play build may have an id of its own).
 */
class ShortcutsTest {
    @Test
    fun theTargetIsTheBuildsOwnId() {
        val template = File("src/main/shortcuts/shortcuts.xml").readText()
        val targets = Regex("android:targetPackage=\"([^\"]*)\"").findAll(template).map { it.groupValues[1] }.toList()
        assertEquals(listOf("\${applicationId}", "\${applicationId}"), targets)
        // Only the written one is a resource, or the two would clash.
        assertFalse(File("src/main/res/xml/shortcuts.xml").exists())
    }
}
