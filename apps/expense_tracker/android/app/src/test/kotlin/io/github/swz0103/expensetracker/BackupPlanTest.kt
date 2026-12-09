package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.IOException

/** The background job follows the rules the app hands over (backup_rules.dart). */
class BackupPlanTest {
    private val day = 86_400_000L

    // 7 days of 86,400,000 ms.
    private val week = 604_800_000L

    // As BackupRules.handover writes it for the ledger marked abc123.
    private val plan = BackupPlan.Handed(
        keepDays = 7,
        keepWeeks = 4,
        keepMonths = 6,
        daily = day,
        weekly = week,
        drive = day,
        phoneName = "記帳本-abc123-20261028-1104.etbk",
        phonePrefix = "記帳本-abc123-",
        suffix = ".etbk",
        driveFolder = "記帳本備份",
    )

    @Test
    fun aFirstBackupIsAlwaysDue() {
        assertTrue(BackupPlan.due(1_000, null, null, 3, week))
    }

    @Test
    fun aBackupWaitsForTheRhythmAndAChange() {
        val last = 1_000_000L
        assertFalse(BackupPlan.due(last + week - 1, last, 2, 3, week))
        assertFalse(BackupPlan.due(last + week, last, 3, 3, week))
        assertTrue(BackupPlan.due(last + week, last, 2, 3, week))
        assertTrue(BackupPlan.due(last + day, last, 2, 3, day))
    }

    @Test
    fun thePhonesRhythmIsTheOneChosenOfThoseHandedOver() {
        assertEquals(day, plan.phoneEvery(daily = true))
        assertEquals(week, plan.phoneEvery(daily = false))
    }

    @Test
    fun aLastBackupNotedAfterNowIsDueAtOnce() {
        // COR-02: noted while the clock was a year on, then put right.
        val now = 1_000_000_000L
        val noted = now + 365 * day
        assertTrue(BackupPlan.due(now, noted, 3, 3, day))
        assertTrue(BackupPlan.due(now, noted, 2, 3, week))
    }

    private val utc = java.util.TimeZone.getTimeZone("UTC")

    /** Midnight UTC of the day [n] days after 2026-01-05, a Monday. */
    private fun dayAt(n: Int): Long = 1_767_571_200_000L + n * day

    @Test
    fun theDaysWeeksAndMonthsAreTheAppsOwn() {
        // 1970-01-01 was a Thursday: day 0, in the week of day -3 to 3.
        assertEquals(0L, BackupPlan.dayOf(0, utc))
        assertEquals(-1L, BackupPlan.dayOf(-1, utc))
        assertEquals(0L, BackupPlan.weekOf(-3))
        assertEquals(0L, BackupPlan.weekOf(3))
        assertEquals(1L, BackupPlan.weekOf(4))
        assertEquals(-1L, BackupPlan.weekOf(-4))
        assertEquals(2026 * 12, BackupPlan.monthOf(dayAt(0), utc))
        assertEquals(2026 * 12 + 1, BackupPlan.monthOf(dayAt(30), utc))
    }

    @Test
    fun aYearOfDailyBackupsKeepsSevenDaysFourWeeksAndSixMonths() {
        // COR-06: as backup_keeping_test.dart, one a day for a year.
        val backups = (0 until 365).map { BackupPlan.Kept(it, it, dayAt(it) + 9 * 3_600_000L) }
        val gone = BackupPlan.beyond(backups, 364, plan).toSet()
        val kept = (0 until 365).filter { it !in gone }
        assertTrue(kept.containsAll((358..364).toList()))
        assertTrue(kept.size <= 7 + 4 + 6)
        assertTrue(kept.minOrNull()!! < 364 - 120)
    }

    @Test
    fun theOneJustWrittenStaysWhateverTheClockSaid() {
        // COR-02: written while the clock was reset to 2016, of the newest
        // revision: never let go, nor taken for the oldest.
        val backups = (0 until 20).map { BackupPlan.Kept("d$it", it, dayAt(it)) } +
            BackupPlan.Kept("2016", 20, dayAt(-3650))
        val gone = BackupPlan.beyond(backups, 20, plan) { it == "2016" }
        assertFalse("2016" in gone)
        assertEquals("2016", BackupPlan.inOrder(backups, 20).first().item)
    }

    @Test
    fun backupsFromBeforeARestoreComeAfterTheBooksOwn() {
        val backups = listOf(
            BackupPlan.Kept("before", 110, dayAt(5)),
            BackupPlan.Kept("unread", null, dayAt(9)),
            BackupPlan.Kept("now", 51, dayAt(10)),
            BackupPlan.Kept("then", 50, dayAt(8)),
        )
        assertEquals(
            listOf("now", "then", "unread", "before"),
            BackupPlan.inOrder(backups, 51).map { it.item },
        )
    }

    @Test
    fun onlyThisLedgersOlderBackupsAreLetGo() {
        val ours = (1..9).map {
            BackupPlan.FolderBackup("id$it", "記帳本-abc123-2026100$it-0900.etbk", it, 0)
        }
        val files = ours + listOf(
            BackupPlan.FolderBackup("z", "記帳本-zzz999-20260101-0900.etbk", 1, 0),
            BackupPlan.FolderBackup("t", "記帳本-abc123-notes.txt", null, 0),
            BackupPlan.FolderBackup("o", "other.etbk", null, 0),
        )
        // Nine days in a row: the two oldest go, the week and month of
        // those kept already having theirs.
        assertEquals(listOf("id2", "id1"), BackupPlan.beyondKept(files, plan, 9, "id9"))
    }

    @Test
    fun aBackupsTimeIsReadFromItsNameAndDrivesFromDrive() {
        assertEquals(
            dayAt(0) + 9 * 3_600_000L + 4 * 60_000L,
            BackupPlan.takenAt("記帳本-abc123-20260105-0904.etbk", plan, utc),
        )
        assertNull(BackupPlan.takenAt("記帳本-abc123-notes.etbk", plan, utc))
        assertEquals(dayAt(0) + 3_723_456L, BackupPlan.driveTime("2026-01-05T01:02:03.456Z"))
        assertEquals(dayAt(0) + 3_723_000L, BackupPlan.driveTime("2026-01-05T01:02:03Z"))
        assertNull(BackupPlan.driveTime("yesterday"))
    }

    @Test
    fun theRevisionIsReadFromABackupsHeader() {
        // The keyring is a string of its own: a revision quoted in it is
        // not the header's.
        val header = ("{\"format\":\"ExpenseTracker-backup\"," +
            "\"keyring\":\"{\\\"revision\\\":9}\",\"revision\":42}").toByteArray(Charsets.UTF_8)
        val length = header.size
        val leading = "ETV2BK3\n".toByteArray(Charsets.US_ASCII) +
            byteArrayOf((length ushr 24).toByte(), (length ushr 16).toByte(), (length ushr 8).toByte(), length.toByte()) +
            header
        assertEquals(length, BackupPlan.headerLength(leading.copyOf(BackupPlan.HEAD_START)))
        assertEquals(42, BackupPlan.revisionIn(leading))
        assertNull(BackupPlan.revisionIn(leading.copyOf(leading.size - 1)))
        assertNull(BackupPlan.headerLength("not a backup".toByteArray()))
    }

    /** Runs [places] in turn, [noted] written down into [kept]. */
    private fun inTurn(
        places: List<() -> Unit>,
        noted: Map<String, Int>,
        kept: MutableList<String>,
        written: String? = null,
        write: (String) -> Unit = { kept.add(it) },
    ) = BackupPlan.inTurn(places, { noted.toSortedMap().toString() }, written, write)

    @Test
    fun aStopDuringTheSecondPlaceKeepsWhatTheFirstReceived() {
        // Review 26 finding 2: the folder copy is noted, then the Drive
        // upload is stopped between two parts.
        val noted = mutableMapOf<String, Int>()
        val kept = mutableListOf<String>()
        try {
            inTurn(
                listOf(
                    { noted["phone"] = 3 },
                    { throw BackgroundWork.Stopped() },
                ),
                noted,
                kept,
            )
            fail("the stop goes on to the worker")
        } catch (e: BackgroundWork.Stopped) {
            // Expected: the run ends where it is.
        }
        // Written once, after the folder: nothing changed after it.
        assertEquals(listOf("{phone=3}"), kept)
    }

    @Test
    fun aRunThatEndsWellWritesEachChangeOnce() {
        val noted = mutableMapOf<String, Int>()
        val kept = mutableListOf<String>()
        inTurn(listOf({ noted["phone"] = 3 }, { noted["drive"] = 3 }), noted, kept)
        assertEquals(listOf("{phone=3}", "{drive=3, phone=3}"), kept)
    }

    @Test
    fun aRunWithNothingDueWritesNothing() {
        // Review 28 finding 4: Drive unlinked, the folder not due; the
        // file already holds what is noted.
        val noted = mapOf("phone" to 3)
        val kept = mutableListOf<String>()
        inTurn(listOf({}, {}), noted, kept, written = "{phone=3}")
        assertEquals(emptyList<String>(), kept)
    }

    @Test
    fun aRunDeliveredOnlyToTheFolderWritesOnce() {
        // Drive unlinked: the folder's copy is noted, then nothing more.
        val noted = mutableMapOf("phone" to 2)
        val kept = mutableListOf<String>()
        inTurn(listOf({ noted["phone"] = 3 }, {}), noted, kept, written = "{phone=2}")
        assertEquals(listOf("{phone=3}"), kept)
    }

    @Test
    fun aStopInTheFirstPlaceStillKeepsWhatWasNotedBefore() {
        val noted = mutableMapOf<String, Int>()
        val kept = mutableListOf<String>()
        try {
            inTurn(
                listOf(
                    {
                        noted["problem"] = 1
                        throw BackgroundWork.Stopped()
                    },
                    { kept.add("drive ran") },
                ),
                noted,
                kept,
            )
            fail("the stop goes on to the worker")
        } catch (e: BackgroundWork.Stopped) {
            // Expected.
        }
        assertEquals(listOf("{problem=1}"), kept)
    }

    @Test
    fun aStopIsNotReplacedByAFailureToWriteDown() {
        // Review 28 finding 4: the Drive stage is stopped, and writing
        // down then fails as the storage is full.
        val noted = mutableMapOf<String, Int>()
        val full = IOException("No space left on device")
        try {
            inTurn(
                listOf(
                    { noted["phone"] = 3 },
                    {
                        noted["drive"] = 1
                        throw BackgroundWork.Stopped()
                    },
                ),
                noted,
                mutableListOf(),
                write = { if (it.contains("drive")) throw full },
            )
            fail("the stop goes on to the worker")
        } catch (e: BackgroundWork.Stopped) {
            assertEquals(listOf<Throwable>(full), e.suppressed.toList())
        }
    }

    @Test
    fun aStopInTheFirstPlaceIsNotReplacedEither() {
        val full = IOException("No space left on device")
        try {
            inTurn(
                listOf({ throw BackgroundWork.Stopped() }, {}),
                mapOf("phone" to 3),
                mutableListOf(),
                write = { throw full },
            )
            fail("the stop goes on to the worker")
        } catch (e: BackgroundWork.Stopped) {
            assertEquals(listOf<Throwable>(full), e.suppressed.toList())
        }
    }

    @Test
    fun aFailureToWriteDownAfterARunThatWentWellIsThrown() {
        val full = IOException("No space left on device")
        try {
            inTurn(listOf({}, {}), mapOf("phone" to 3), mutableListOf(), write = { throw full })
            fail("the failure goes on to the worker")
        } catch (e: IOException) {
            assertEquals(full, e)
        }
    }

    @Test
    fun theLogIsToldTheTypeAndStatusNeverTheWords() {
        // Review 33: a server's sentence or a file's name never goes to
        // the app's error log.
        assertEquals(
            "IOException",
            BackupPlan.problemOf(IOException("/storage/emulated/0/Documents/王小明 alice@example.com")),
        )
        assertEquals("Refused HTTP 403", BackupPlan.problemOf(DriveUploader.Refused(403, "HTTP 403")))
        assertEquals("Refused", BackupPlan.problemOf(DriveUploader.Refused(0, "no upload address")))
    }

    @Test
    fun aFolderRefusingIsHandedAsItsCodeNotWords() {
        // Review 34: the app records the code; no Chinese goes through.
        assertEquals("FolderDenied", BackupPlan.problemOf(BackupPlan.FolderDenied()))
        assertEquals("IllegalStateException", BackupPlan.problemOf(IllegalStateException("沒有存取權")))
    }

    @Test
    fun aFailureWithNoNameOfItsOwnIsUnknown() {
        val anonymous = object : Exception("alice@example.com") {}
        assertEquals("Unknown", BackupPlan.problemOf(anonymous))
    }
}
