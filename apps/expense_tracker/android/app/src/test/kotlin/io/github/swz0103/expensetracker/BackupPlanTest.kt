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
    fun afterARestoreTheBackupsFromBeforeItKeepTheirNewestDays() {
        // Review 119, as backup_keeping_test.dart: a backup a day for 60
        // days, revisions 0 to 590; the book restored to revision 300,
        // then the backup of 301 written. Those from before the restore
        // keep their own newest and days, weeks and months.
        val backups = (0 until 60).map { BackupPlan.Kept("d$it", it * 10, dayAt(it) + 9 * 3_600_000L) } +
            BackupPlan.Kept("new", 301, dayAt(60) + 9 * 3_600_000L)
        val gone = BackupPlan.beyond(backups, 301, plan) { it == "new" }.toSet()
        for (i in 53 until 60) assertFalse("d$i", "d$i" in gone)
        assertFalse("new" in gone)
        assertFalse("d30" in gone)
        assertTrue(backups.size - gone.size <= 2 * (7 + 4 + 6))
    }

    @Test
    fun unreadBackupsKeepTheirNewestAndDaysOfTheirOwn() {
        val backups = (0 until 30).map { BackupPlan.Kept("r$it", it, dayAt(it)) } +
            BackupPlan.Kept("unread", null, dayAt(10))
        assertFalse("unread" in BackupPlan.beyond(backups, 29, plan))
    }

    @Test
    fun aCopyThatDoesNotReadBackIsTakenAway() {
        // Review 119: tried again and again, it never leaves copy after copy.
        val deleted = mutableListOf<String>()
        BackupPlan.readBack("new", 7, { 7 }) { deleted.add(it) }
        assertEquals(emptyList<String>(), deleted)
        for (said in listOf<Int?>(6, null)) {
            try {
                BackupPlan.readBack("new", 7, { said }) { deleted.add(it) }
                fail("read back as $said")
            } catch (e: BackupPlan.CopyUnread) {
                // Said unread.
            }
        }
        assertEquals(listOf("new", "new"), deleted)
        // One that cannot be taken away is still said unread.
        try {
            BackupPlan.readBack("new", 7, { 6 }) { throw IOException("gone") }
            fail("read back")
        } catch (e: BackupPlan.CopyUnread) {
            assertEquals(1, e.suppressed.size)
        }
    }

    @Test
    fun aV2ReadyKeepingACountKeepsTheAppsDaysWeeksAndMonths() {
        // Review 119: a ready.json of v2, left before the update, until
        // the app hands over its plan again.
        assertEquals(Triple(7, 4, 6), BackupPlan.keeping(null, null, null, 5))
        assertEquals(Triple(3, 2, 1), BackupPlan.keeping(3, 2, 1, null))
        assertEquals(Triple(3, 2, 1), BackupPlan.keeping(3, 2, 1, 5))
        assertNull(BackupPlan.keeping(null, null, null, null))
        assertNull(BackupPlan.keeping(3, null, 1, null))
    }

    @Test
    fun theLastDeliveryNotedAfterNowIsNotTaken() {
        // Review 119: the app's note of a clock set a year on does not
        // make a backup due at every run once the job has delivered.
        val now = 1_000_000_000L
        val ahead = now + 365 * day
        assertEquals(now - day to 4, BackupPlan.lastOf(now, ahead, 5, now - day, 4))
        assertEquals(now - day to 4, BackupPlan.lastOf(now, now - 2 * day, 3, now - day, 4))
        assertEquals(now - day to 5, BackupPlan.lastOf(now, now - day, 5, now - 2 * day, 4))
        assertEquals(now - day to 5, BackupPlan.lastOf(now, now - day, 5, ahead, 6))
        assertEquals(now - day to 5, BackupPlan.lastOf(now, now - day, 5, null, null))
        assertEquals(null to null, BackupPlan.lastOf(now, ahead, 5, null, null))
    }

    @Test
    fun everyPageIsReadUpToTheMost() {
        // Review 119: Drive's backups past its first page are kept too,
        // as the app reads them (drive_backup.dart).
        val asked = mutableListOf<String?>()
        val pages = mapOf<String?, Pair<List<Int>, String?>>(
            null to (listOf(1, 2) to "b"),
            "b" to (listOf(3) to "c"),
            "c" to (listOf(4) to ""),
        )
        assertEquals(listOf(1, 2, 3, 4), BackupPlan.allPages(50) { asked.add(it); pages.getValue(it) })
        assertEquals(listOf(null, "b", "c"), asked)
        assertEquals(listOf(1, 2), BackupPlan.allPages(1) { pages.getValue(it) })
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
