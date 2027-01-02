package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** A backup and its token go only to Google's own upload host, marked as the app marks its own. */
class DriveUploaderTest {
    @Test
    fun googleUploadAddressesAreAccepted() {
        assertTrue(
            DriveUploader.isGoogleUpload(
                "https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable&upload_id=x",
            ),
        )
        assertTrue(DriveUploader.isGoogleUpload("https://content.googleapis.com/upload"))
    }

    @Test
    fun otherHostsAndPlainHttpAreRefused() {
        assertFalse(DriveUploader.isGoogleUpload("http://www.googleapis.com/upload"))
        assertFalse(DriveUploader.isGoogleUpload("https://googleapis.com.example.org/upload"))
        assertFalse(DriveUploader.isGoogleUpload("https://evilgoogleapis.com/upload"))
        assertFalse(DriveUploader.isGoogleUpload("not a url"))
    }

    @Test
    fun aBackupIsMarkedWithAllThatTellsItApart() {
        assertEquals(
            mapOf("ledger" to "L1", "lineage" to "a1", "revision" to "12", "epoch" to "2"),
            DriveUploader.Marks("L1", "a1", 12, 2).properties(),
        )
        // Handed over by an older app: what it did not say is left out,
        // never marked as something it is not.
        assertEquals(
            mapOf("ledger" to "L1", "revision" to "12"),
            DriveUploader.Marks("L1", null, 12, null).properties(),
        )
    }
}
