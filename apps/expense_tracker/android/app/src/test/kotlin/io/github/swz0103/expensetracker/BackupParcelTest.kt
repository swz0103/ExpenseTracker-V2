package io.github.swz0103.expensetracker

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File
import java.nio.file.Files

/**
 * A backup with the photos it only names added (BackupParcel.kt), held to
 * the bytes the app reads: test/fixtures/backup_parcel/, which
 * test/scenarios/backup/backup_parcel_test.dart restores.
 */
class BackupParcelTest {
    private val fixture = File("../../test/fixtures/backup_parcel")
    private val photos = File(fixture, "photos.txt").readLines().map {
        val (name, length) = it.split(" ")
        BackupParcel.Photo(name, length.toLong())
    }
    private val whole = File(fixture, "whole.etbk").readBytes()

    @Test
    fun thePhotosFollowTheBackupAndOneGoneIsAnEmptyFrame() {
        val parcel = BackupParcel(File(fixture, "base.etbk"), photos, fixture)
        assertEquals("base.etbk", parcel.name)
        assertEquals(whole.size.toLong(), parcel.size)
        assertArrayEquals(whole, parcel.open().use { it.readBytes() })
    }

    @Test
    fun anUploadGoesOnFromAnyByte() {
        val parcel = BackupParcel(File(fixture, "base.etbk"), photos, fixture)
        for (from in 0..whole.size) {
            val rest = parcel.open(from.toLong()).use { it.readBytes() }
            assertArrayEquals("from $from", whole.copyOfRange(from, whole.size), rest)
        }
    }

    @Test
    fun readByteByByteItIsTheSame() {
        val parcel = BackupParcel(File(fixture, "base.etbk"), photos, fixture)
        parcel.open().use { input ->
            whole.forEachIndexed { i, byte -> assertEquals("byte $i", byte.toInt() and 0xff, input.read()) }
            assertEquals(-1, input.read())
        }
    }

    @Test
    fun aPhotoOfAnotherLengthIsNotTheOneNamedAndABackupAloneIsItself() {
        val dir = Files.createTempDirectory("parcel").toFile()
        try {
            val base = File(dir, "b.etbk").apply { writeBytes(byteArrayOf(1, 2, 3)) }
            File(dir, "p.etr").writeBytes(byteArrayOf(9, 9))
            val other = BackupParcel(base, listOf(BackupParcel.Photo("p.etr", 3)), dir)
            assertArrayEquals(byteArrayOf(1, 2, 3, 0, 0, 0, 0), other.open().use { it.readBytes() })
            val named = BackupParcel(base, listOf(BackupParcel.Photo("p.etr", 2)), dir)
            assertArrayEquals(byteArrayOf(1, 2, 3, 0, 0, 0, 2, 9, 9), named.open().use { it.readBytes() })
            val alone = BackupParcel(base)
            assertEquals(3L, alone.size)
            assertArrayEquals(byteArrayOf(1, 2, 3), alone.open().use { it.readBytes() })
        } finally {
            dir.deleteRecursively()
        }
    }
}
