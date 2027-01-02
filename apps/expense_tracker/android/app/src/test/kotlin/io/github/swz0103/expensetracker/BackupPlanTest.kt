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
        readable = setOf(3, 4, 5),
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
        // Noted while the clock was a year on, then put right.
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

    /** A backup of lineage [lineage]. */
    private fun <T> kept(item: T, revision: Int?, at: Long, lineage: String? = "L") =
        BackupPlan.Kept(item, revision, at, lineage)

    @Test
    fun aYearOfDailyBackupsKeepsSevenDaysFourWeeksAndSixMonths() {
        // As backup_keeping_test.dart, one a day for a year.
        val backups = (0 until 365).map { kept(it, it, dayAt(it) + 9 * 3_600_000L) }
        val gone = BackupPlan.beyond(backups, plan).toSet()
        val kept = (0 until 365).filter { it !in gone }
        assertTrue(kept.containsAll((358..364).toList()))
        assertTrue(kept.size <= 7 + 4 + 6)
        assertTrue(kept.minOrNull()!! < 364 - 120)
    }

    @Test
    fun theOneJustWrittenStaysWhateverTheClockSaid() {
        // Written while the clock was reset to 2016, of the newest
        // revision: never let go, and the newest of its lineage.
        val backups = (0 until 20).map { kept("d$it", it, dayAt(it)) } +
            kept("2016", 20, dayAt(-3650))
        val gone = BackupPlan.beyond(backups, plan) { it == "2016" }
        assertFalse("2016" in gone)
        assertFalse("d19" in gone)
    }

    @Test
    fun restoredTwiceTheBookBetweenKeepsItsNewestAndItsDays() {
        // As backup_keeping_test.dart.
        val backups = (0 until 60).map { kept("d$it", it * 10, dayAt(it), "A") } +
            (0 until 10).map { kept("m$it", 301 + it, dayAt(60 + it), "B") } +
            kept("n", 101, dayAt(70), "C")
        val gone = BackupPlan.beyond(backups, plan) { it == "n" }.toSet()
        for (i in 3 until 10) assertFalse("m$i", "m$i" in gone)
        assertFalse("d59" in gone)
        assertFalse("n" in gone)
    }

    @Test
    fun twoPhonesOfOneBookKeepTheirOwn() {
        // The higher revisions of one never push out the other.
        val backups = (0 until 40).flatMap {
            listOf(kept("a$it", 1000 + it, dayAt(it) + 60_000L, "A"), kept("b$it", 300 + it, dayAt(it), "B"))
        }
        val gone = BackupPlan.beyond(backups, plan) { it == "a39" }.toSet()
        for (i in 33 until 40) {
            assertFalse("a$i" in gone)
            assertFalse("b$i" in gone)
        }
    }

    @Test
    fun unreadBackupsAndThoseWithoutALineageAreNeverLetGo() {
        // Unread this time, or written before backups
        // carried a lineage, as backup_keeping_test.dart.
        val backups = (0 until 30).map { kept("r$it", it, dayAt(it)) } +
            (0 until 30).map { kept("u$it", null, dayAt(it), null) } +
            (0 until 30).map { kept("o$it", it, dayAt(it), null) }
        val gone = BackupPlan.beyond(backups, plan) { it == "r29" }
        assertTrue(gone.isNotEmpty())
        assertTrue(gone.all { it.startsWith("r") })
    }

    @Test
    fun anotherPhonesBackupsStayWhateverItsClockAndHowManyHistories() {
        // Phone B's clock a year behind, A
        // restored once, and six histories of older restores: B's last
        // week, and every history's newest, stay.
        val backups = (-40..-11).map { kept("LA0@${500 + it}", 500 + it, dayAt(400 + it), "la0") } +
            (-10..0).map { kept("LA@${600 + it}", 600 + it, dayAt(400 + it), "la") } +
            (-40..0).map { kept("LB@${300 + it}", 300 + it, dayAt(35 + it), "lb") } +
            (0 until 6).map { kept("old$it", 100 + it, dayAt(340 - it), "o$it") }
        val gone = BackupPlan.beyond(backups, plan) { it == "LA@600" }.toSet()
        for (d in -6..0) assertFalse("LB@${300 + d}", "LB@${300 + d}" in gone)
        for (newest in listOf("LA0@489", "LA@600", "LB@300") + (0 until 6).map { "old$it" }) {
            assertFalse(newest, newest in gone)
        }
    }

    @Test
    fun theSameCasesAsTheAppKeepTheSame() {
        // The cases that
        // test/scenarios/backup/backup_keeping_property_test.dart wrote, of
        // histories with restores, clocks set wrong, unread files, backups
        // from before lineages and two phones, with what the app let go.
        // The app's fixtures folder, from Gradle (app/build.gradle.kts), so
        // the test reads it from wherever it is run.
        val fixtures = System.getProperty("expensetracker.fixtures")
            ?: error("expensetracker.fixtures is not set: run the tests through Gradle.")
        val cases = BackupCases.read(java.io.File(fixtures, "backup_keeping_cases.txt"))
        assertTrue(cases.size > 100)
        // In UTC as the app wrote them; the JVM's own zone is put back
        // after, so no later test runs in a zone it did not choose.
        val zone = java.util.TimeZone.getDefault()
        java.util.TimeZone.setDefault(utc)
        try {
            for (case in cases) {
                val gone = BackupPlan.beyond(case.backups, plan) { it == case.written }
                assertEquals("case ${case.name}", case.gone, gone)
            }
        } finally {
            java.util.TimeZone.setDefault(zone)
        }
    }

    @Test
    fun aCopyThatDoesNotReadBackIsTakenAway() {
        // Tried again and again, it never leaves copy after copy.
        val deleted = mutableListOf<String>()
        BackupPlan.readBack("new", 7 to "k1", { 7 to "k1" }) { deleted.add(it) }
        assertEquals(emptyList<String>(), deleted)
        // Of another lineage, as PhoneBackup reads it back.
        for (said in listOf(6 to "k1", 7 to "k2", 7 to null, null)) {
            try {
                BackupPlan.readBack("new", 7 to "k1", { said }) { deleted.add(it) }
                fail("read back as $said")
            } catch (e: BackupPlan.CopyUnread) {
                // Said unread.
            }
        }
        assertEquals(listOf("new", "new", "new", "new"), deleted)
        // One that cannot be taken away is still said unread.
        try {
            BackupPlan.readBack("new", 7 to "k1", { 6 to "k1" }) { throw IOException("gone") }
            fail("read back")
        } catch (e: BackupPlan.CopyUnread) {
            assertEquals(1, e.suppressed.size)
        }
    }

    @Test
    fun aV2ReadyKeepingACountKeepsTheAppsDaysWeeksAndMonths() {
        // A ready.json of v2, left before the update, until
        // the app hands over its plan again.
        assertEquals(Triple(7, 4, 6), BackupPlan.keeping(null, null, null, 5))
        assertEquals(Triple(3, 2, 1), BackupPlan.keeping(3, 2, 1, null))
        assertEquals(Triple(3, 2, 1), BackupPlan.keeping(3, 2, 1, 5))
        assertNull(BackupPlan.keeping(null, null, null, null))
        assertNull(BackupPlan.keeping(3, null, 1, null))
    }

    @Test
    fun theLastDeliveryNotedAfterNowIsNotTaken() {
        // The app's note of a clock set a year on does not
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
        // Drive's backups past its first page are kept too,
        // as the app reads them (drive_backup.dart).
        val asked = mutableListOf<String?>()
        val pages = mapOf<String?, Pair<List<Int>, String?>>(
            null to (listOf(1, 2) to "b"),
            "b" to (listOf(3) to "c"),
            "c" to (listOf(4) to ""),
        )
        assertEquals(listOf(1, 2, 3, 4) to true, BackupPlan.allPages(50) { asked.add(it); pages.getValue(it) })
        assertEquals(listOf(null, "b", "c"), asked)
        // Cut off at the most, it says there is more.
        assertEquals(listOf(1, 2) to false, BackupPlan.allPages(1) { pages.getValue(it) })
    }

    @Test
    fun onlyThisLedgersOlderBackupsAreLetGo() {
        val ours = (1..9).map {
            BackupPlan.FolderBackup("id$it", "記帳本-abc123-2026100$it-0900.etbk", it, 0, "k1")
        }
        val files = ours + listOf(
            BackupPlan.FolderBackup("z", "記帳本-zzz999-20260101-0900.etbk", 1, 0),
            BackupPlan.FolderBackup("t", "記帳本-abc123-notes.txt", null, 0),
            BackupPlan.FolderBackup("o", "other.etbk", null, 0),
        )
        // Nine days in a row: the two oldest go, the week and month of
        // those kept already having theirs.
        assertEquals(listOf("id2", "id1"), BackupPlan.beyondKept(files, plan, "id9"))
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

    /** A backup's first bytes, of the header [json]. */
    private fun leading(json: String): ByteArray {
        val header = json.toByteArray(Charsets.UTF_8)
        val length = header.size
        return "ETV2BK3\n".toByteArray(Charsets.US_ASCII) +
            byteArrayOf((length ushr 24).toByte(), (length ushr 16).toByte(), (length ushr 8).toByte(), length.toByte()) +
            header
    }

    @Test
    fun theRevisionIsReadFromABackupsHeader() {
        // The keyring is a string of its own: a revision quoted in it is
        // not the header's.
        val json = "{\"format\":\"ExpenseTracker-backup\",\"version\":5," +
            "\"keyring\":\"{\\\"revision\\\":9,\\\"version\\\":6}\",\"revision\":42}"
        val leading = leading(json)
        val length = leading.size - BackupPlan.HEAD_START
        assertEquals(length, BackupPlan.headerLength(leading.copyOf(BackupPlan.HEAD_START)))
        assertEquals(42 to null, BackupPlan.markIn(leading, plan.readable))
        assertNull(BackupPlan.markIn(leading.copyOf(leading.size - 1), plan.readable))
        assertNull(BackupPlan.headerLength("not a backup".toByteArray()))
        assertNull(BackupPlan.lineageIn(leading))
    }

    @Test
    fun aHeaderTheAppDoesNotReadIsUnreadHereToo() {
        // As LedgerBackup.headerOf, of a version it reads
        // (3, 4, 5) and of its format.
        fun header(format: String, version: Int) =
            leading("{\"format\":\"$format\",\"version\":$version,\"backupId\":\"a~k1\",\"revision\":7}")
        val readable = plan.readable
        for (version in 3..5) assertEquals(7 to "k1", BackupPlan.markIn(header("ExpenseTracker-backup", version), readable))
        assertNull(BackupPlan.markIn(header("ExpenseTracker-backup", 6), readable))
        assertNull(BackupPlan.markIn(header("ExpenseTracker-backup", 2), readable))
        assertNull(BackupPlan.markIn(header("Other-backup", 5), readable))
        assertNull(BackupPlan.markIn(leading("{\"version\":5,\"revision\":7}"), readable))
    }

    @Test
    fun theVersionsReadAreTheOnesHandedOver() {
        // An app that reads version 6 hands it over, and the copy
        // it wrote reads back; a ready.json of v4 handed none, and its
        // backup, of a version that app wrote, is read as then.
        val six = leading("{\"format\":\"ExpenseTracker-backup\",\"version\":6,\"backupId\":\"a~k1\",\"revision\":7}")
        assertEquals(7 to "k1", BackupPlan.markIn(six, setOf(3, 4, 5, 6)))
        assertNull(BackupPlan.markIn(six, BackupPlan.V4_READABLE))
        assertEquals(setOf(3, 4, 5), BackupPlan.V4_READABLE)
    }

    @Test
    fun noVersionHandedOverReadsAsV4NeverAsNone() {
        // An empty `readable` (damaged, or handed over wrong) read
        // as is took every backup for unreadable: the copy just written
        // deleted, the old ones kept for good.
        val five = leading("{\"format\":\"ExpenseTracker-backup\",\"version\":5,\"backupId\":\"a~k1\",\"revision\":7}")
        assertEquals(BackupPlan.V4_READABLE, BackupPlan.readableOf(emptySet()))
        assertEquals(BackupPlan.V4_READABLE, BackupPlan.readableOf(null))
        assertEquals(setOf(3, 4, 5, 6), BackupPlan.readableOf(setOf(3, 4, 5, 6)))
        assertEquals(7 to "k1", BackupPlan.markIn(five, BackupPlan.readableOf(emptySet())))
    }

    @Test
    fun theLineageIsReadFromTheEndOfABackupsId() {
        // As BookLineage.inId; one quoted in the keyring is not the header's.
        assertEquals("3k9z", BackupPlan.lineageIn(leading("{\"backupId\":\"0190-ab~3k9z\",\"revision\":1}")))
        assertNull(BackupPlan.lineageIn(leading("{\"backupId\":\"0190c1d2-aaaa-7bbb\",\"revision\":1}")))
        assertNull(BackupPlan.lineageIn(leading("{\"backupId\":\"x~AB\",\"revision\":1}")))
        assertNull(
            BackupPlan.lineageIn(
                leading("{\"keyring\":\"{\\\"backupId\\\":\\\"y~9\\\"}\",\"revision\":1}"),
            ),
        )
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
        // The folder copy is noted, then the Drive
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
        // Drive unlinked, the folder not due; the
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
        // The Drive stage is stopped, and writing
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
    fun aFailureToWriteDownKeepsNoLaterPlaceFromTheBackup() {
        val noted = mutableMapOf<String, Int>()
        val kept = mutableListOf<String>()
        var fails = true
        // Writes again by the end: nothing was lost.
        inTurn(
            listOf({ noted["phone"] = 3 }, { noted["drive"] = 3 }),
            noted,
            kept,
            write = { if (fails) throw IOException("busy").also { fails = false } else kept.add(it) },
        )
        assertEquals(listOf("{drive=3, phone=3}"), kept)
        // Never again: the later place still had its turn, and it is said.
        val full = IOException("No space left on device")
        noted.clear()
        try {
            inTurn(
                listOf({ noted["phone"] = 3 }, { noted["drive"] = 3 }),
                noted,
                mutableListOf(),
                write = { throw full },
            )
            fail("the failure goes on to the worker")
        } catch (e: IOException) {
            assertEquals(full, e)
        }
        assertEquals(setOf("phone", "drive"), noted.keys)
    }

    @Test
    fun aPlaceTakesTheCopyWithThePhotosOrWithoutAsAskedOrNone() {
        // The folder's with the photos, and Drive's own without.
        val both = BackupPlan.Waiting("a.etbk", true, "b.etbk")
        assertEquals("a.etbk", both.copy(withPhotos = true))
        assertEquals("b.etbk", both.copy(withPhotos = false))
        // Written for the folder alone, or before the photos were turned
        // off: never sent to Drive in place of one without them.
        val whole = BackupPlan.Waiting("a.etbk", true, null)
        assertEquals("a.etbk", whole.copy(withPhotos = true))
        assertNull(whole.copy(withPhotos = false))
        // Written for Drive alone, without them: not the folder's.
        val bare = BackupPlan.Waiting("a.etbk", false, null)
        assertNull(bare.copy(withPhotos = true))
        assertEquals("a.etbk", bare.copy(withPhotos = false))
        // An older app did not say: taken as with them.
        val untold = BackupPlan.Waiting("a.etbk", null, null)
        assertEquals("a.etbk", untold.copy(withPhotos = true))
        assertNull(untold.copy(withPhotos = false))
        assertEquals("b.etbk", BackupPlan.Waiting("a.etbk", null, "b.etbk").copy(withPhotos = false))
        assertNull(BackupPlan.Waiting(null, true, null).copy(withPhotos = true))
    }

    @Test
    fun whatTheAccountBeforeReceivedIsNotOnTheOneLinkedNow() {
        assertFalse(BackupPlan.sinceLinked(now = 100, since = 50, at = 49))
        assertTrue(BackupPlan.sinceLinked(now = 100, since = 50, at = 50))
        // An older app did not say when.
        assertTrue(BackupPlan.sinceLinked(now = 100, since = null, at = 1))
        // Linked by a clock set ahead: nothing is held back for it.
        assertTrue(BackupPlan.sinceLinked(now = 100, since = 200, at = 49))
    }

    @Test
    fun aCopyMissingOrNotNotedIsHandedAsItsCode() {
        assertEquals("CopyMissing", BackupPlan.problemOf(BackupPlan.CopyMissing()))
        assertEquals("NotNoted", BackupPlan.problemOf(BackupPlan.NotNoted()))
    }

    @Test
    fun theLogIsToldTheTypeAndStatusNeverTheWords() {
        // A server's sentence or a file's name never goes to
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
        // The app records the code; no Chinese goes through.
        assertEquals("FolderDenied", BackupPlan.problemOf(BackupPlan.FolderDenied()))
        assertEquals("IllegalStateException", BackupPlan.problemOf(IllegalStateException("沒有存取權")))
    }

    @Test
    fun aFailureWithNoNameOfItsOwnIsUnknown() {
        val anonymous = object : Exception("alice@example.com") {}
        assertEquals("Unknown", BackupPlan.problemOf(anonymous))
    }
}
