package io.github.swz0103.expensetracker

import java.util.Calendar
import java.util.TimeZone
import java.util.concurrent.TimeUnit

/**
 * How the background job (BackupWorker.kt) decides; kept apart from
 * Android so it is tested on its own. The rules themselves (how many
 * stay, how often, the names) are the app's (backup_rules.dart): the app
 * hands them over with each backup, as [Handed], and this side keeps none.
 */
internal object BackupPlan {
    /**
     * The rules handed over with a backup (`plan` in the outbox's
     * ready.json, `BackupRules.handover`): which backups stay (the newest
     * of the last [keepDays] days, [keepWeeks] weeks and [keepMonths]
     * months, in each lineage), the
     * phone folder's two rhythms and Drive's (milliseconds), the name this
     * backup takes in the phone's folder and how this ledger's names start
     * and end there, the Drive folder's name, and the header versions the
     * app reads ([readable], `BackupHeader.readable`).
     */
    data class Handed(
        val keepDays: Int,
        val keepWeeks: Int,
        val keepMonths: Int,
        val daily: Long,
        val weekly: Long,
        val drive: Long,
        val phoneName: String,
        val phonePrefix: String,
        val suffix: String,
        val driveFolder: String,
        val readable: Set<Int> = V4_READABLE,
    ) {
        /** The phone folder's rhythm the person chose. */
        fun phoneEvery(daily: Boolean): Long = if (daily) this.daily else weekly
    }

    /**
     * Whether a backup of [revision] is due at [now]: none was made yet,
     * or the last one, at [last] of [lastRevision], is at least [every]
     * old and the ledger changed since. One noted after [now] was noted by
     * a clock set wrong: it is due at once, and noting it puts the
     * time right, as `BackupRules.due` says.
     */
    fun due(now: Long, last: Long?, lastRevision: Int?, revision: Int, every: Long): Boolean =
        last == null || last > now || (now - last >= every && lastRevision != revision)

    /**
     * Delivers to [places] in turn, writing down what was noted ([noted])
     * with [write] after each and however the run ends: a run stopped (or
     * failing) at a later place still keeps that an earlier one received
     * the backup, so it is not copied there again. It is
     * written only when it changed since the last write, [written] being
     * what is there already (null for nothing): a run that delivers
     * nothing writes nothing. A failure to write down after a place
     * keeps none of the later ones from the backup: it is tried again at
     * the end, and thrown only when that fails too. After a place that
     * failed, or was stopped, it never takes that one's place: it is
     * added to it as suppressed, so a stop still ends the run as a stop.
     */
    fun inTurn(
        places: List<() -> Unit>,
        noted: () -> String,
        written: String?,
        write: (String) -> Unit,
    ) {
        var last = written
        fun keep() {
            val now = noted()
            if (now == last) return
            write(now)
            last = now
        }
        var failure: Throwable? = null
        try {
            for (place in places) {
                place()
                try {
                    keep()
                } catch (e: Exception) {
                    // Tried again at the end, which throws it.
                }
            }
        } catch (e: Throwable) {
            failure = e
            throw e
        } finally {
            try {
                keep()
            } catch (e: Exception) {
                val first = failure ?: throw e
                if (first !== e) first.addSuppressed(e)
            }
        }
    }

    /** The phone's folder no longer lets the app write, or no longer opens: one to choose again. */
    class FolderDenied : IllegalStateException(FOLDER_DENIED)

    /** The code of [FolderDenied]; the app has the words for it (BackgroundProblem). */
    const val FOLDER_DENIED = "FolderDenied"

    /** No backup waits as the settings now ask for it, or its file is gone: the app writes one when next left. */
    class CopyMissing : IllegalStateException("CopyMissing")

    /** What was delivered could not be written down ([inTurn]). */
    class NotNoted : IllegalStateException("NotNoted")

    /**
     * The backup waiting, as ready.json names its files: [file], holding
     * the receipt photos or not ([photos]; null from an app before v6,
     * which did not say), and [driveFile], Drive's own copy without them
     * when the phone's folder takes [file].
     */
    data class Waiting(val file: String?, val photos: Boolean?, val driveFile: String?) {
        /**
         * The file for a place that takes the backup [withPhotos] or
         * without; null when none is so: a copy with the photos never
         * goes where they were not asked for, nor one without where they
         * were (`Outbox._holds`). One that did not say is taken as with
         * them.
         */
        fun copy(withPhotos: Boolean): String? = when {
            withPhotos -> file.takeIf { photos != false }
            driveFile != null -> driveFile
            else -> file.takeIf { photos == false }
        }
    }

    /**
     * Whether what was noted at [at] went to the Drive account linked now,
     * at [since], not to one before (null: linked by an older app, which
     * did not say when). One linked after [now] was noted by a clock set
     * wrong, and holds nothing back.
     */
    fun sinceLinked(now: Long, since: Long?, at: Long): Boolean = since == null || since > now || at >= since

    /** The code of a failure with no name of its own to give. */
    const val UNKNOWN = "Unknown"

    /**
     * What the app's error log is told of a failure, as a code in plain
     * ASCII: [FOLDER_DENIED] for the folder refusing, Drive's status when
     * Drive refused, and otherwise the failure's type alone. Never its
     * message, which can quote a server or name a file or an account;
     * the app turns none of it into words of its own.
     */
    fun problemOf(cause: Throwable): String = when {
        cause is FolderDenied -> FOLDER_DENIED
        cause is DriveUploader.Refused && cause.status > 0 -> "Refused HTTP ${cause.status}"
        else -> ScanFault.typeOf(cause)
            .filter { it in 'A'..'Z' || it in 'a'..'z' || it in '0'..'9' }
            .ifEmpty { UNKNOWN }
    }

    /**
     * A backup as the keeping rules see it (backup_keeping.dart): [revision]
     * null when unread; [lineage], the history of the book it holds
     * (`BackupHeader.lineage`), null when unread or written before
     * backups carried one.
     */
    data class Kept<T>(val item: T, val revision: Int?, val at: Long, val lineage: String?)

    /**
     * Of [backups], those to let go, as the app's `BackupKeeping.beyond`
     * tells them: each lineage on its own, whichever
     * phone prunes, in which the higher revision is the newer whatever
     * the clock said: its newest, and the newest of each of its
     * last [Handed.keepDays] days, [Handed.keepWeeks] weeks (Monday to
     * Sunday) and [Handed.keepMonths] months. No lineage is let go whole;
     * those written before backups carried a lineage, and those unread,
     * are never let go here. Never one [kept] says is to stay (the one
     * just written).
     */
    fun <T> beyond(
        backups: List<Kept<T>>,
        plan: Handed,
        kept: (T) -> Boolean = { false },
    ): List<T> {
        val lines = HashMap<String, MutableList<Placed<T>>>()
        backups.forEachIndexed { i, b ->
            val lineage = b.lineage
            if (b.revision != null && lineage != null) lines.getOrPut(lineage) { mutableListOf() }.add(Placed(i, b))
        }
        val gone = mutableListOf<T>()
        for (lineage in lines.keys.sorted()) {
            keep(lines.getValue(lineage).sortedWith(byRevision()), Buckets(), plan, kept, gone)
        }
        return gone
    }

    /** A backup with its place in the list handed: two alike keep that order. */
    private class Placed<T>(val index: Int, val backup: Kept<T>)

    /** The days, weeks and months a group of backups has taken. */
    private class Buckets {
        val days = HashSet<Long>()
        val weeks = HashSet<Long>()
        val months = HashSet<Int>()
    }

    /**
     * Keeps of [group], newest first, the first, those [kept] keeps, and
     * the newest of each day, week and month [buckets] still has room
     * for; adds the others to [gone].
     */
    private fun <T> keep(
        group: List<Placed<T>>,
        buckets: Buckets,
        plan: Handed,
        kept: (T) -> Boolean,
        gone: MutableList<T>,
    ) {
        group.forEachIndexed { j, placed ->
            val b = placed.backup
            val day = dayOf(b.at)
            // Each taken in turn, whatever came before.
            val byDay = take(buckets.days, day, plan.keepDays)
            val byWeek = take(buckets.weeks, weekOf(day), plan.keepWeeks)
            val byMonth = take(buckets.months, monthOf(b.at), plan.keepMonths)
            if (!(j == 0 || kept(b.item) || byDay || byWeek || byMonth)) gone.add(b.item)
        }
    }

    /** Newest first by revision, then by time, then as handed. */
    private fun <T> byRevision(): Comparator<Placed<T>> =
        compareByDescending<Placed<T>> { it.backup.revision ?: 0 }
            .thenByDescending { it.backup.at }
            .thenBy { it.index }

    private fun <K> take(seen: MutableSet<K>, bucket: K, most: Int): Boolean =
        seen.size < most && seen.add(bucket)

    /** The day [at] falls on in [zone], counted from 1970-01-01. */
    fun dayOf(at: Long, zone: TimeZone = TimeZone.getDefault()): Long =
        Math.floorDiv(at + zone.getOffset(at), DAY)

    /** The week, Monday to Sunday, of [day] ([dayOf]): 1970-01-01 was a Thursday. */
    fun weekOf(day: Long): Long = Math.floorDiv(day + 3, 7L)

    /** The calendar month [at] falls in, in [zone]. */
    fun monthOf(at: Long, zone: TimeZone = TimeZone.getDefault()): Int {
        val calendar = Calendar.getInstance(zone)
        calendar.timeInMillis = at
        return calendar.get(Calendar.YEAR) * 12 + calendar.get(Calendar.MONTH)
    }

    // A calendar day of the clock, not a period handed over (BackupRules).
    private val DAY = TimeUnit.DAYS.toMillis(1)

    /**
     * A file in the phone's folder: its id and name, the revision and
     * lineage its header names (null unread, or the lineage of one written
     * before backups carried it) and its last change.
     */
    data class FolderBackup(
        val id: String,
        val name: String,
        val revision: Int?,
        val modified: Long,
        val lineage: String? = null,
    )

    /** Whether [name] is one of this ledger's backups in the phone's folder. */
    fun isOurs(name: String, plan: Handed): Boolean =
        name.startsWith(plan.phonePrefix) && name.endsWith(plan.suffix)

    /**
     * Of the files in the phone's folder, the ids of this ledger's
     * ([isOurs]) beyond those kept ([beyond]); never [written], the one
     * just written. Other files, and other ledgers' backups, are never
     * among them.
     */
    fun beyondKept(files: List<FolderBackup>, plan: Handed, written: String): List<String> =
        beyond(
            files.filter { isOurs(it.name, plan) }
                .map { Kept(it.id, it.revision, takenAt(it.name, plan) ?: it.modified, it.lineage) },
            plan,
        ) { it == written }

    /** When a backup named [name] in the phone's folder was taken, by its name (yyyyMMdd-HHmm, the phone's clock); null without one. */
    fun takenAt(name: String, plan: Handed, zone: TimeZone = TimeZone.getDefault()): Long? {
        if (!name.startsWith(plan.phonePrefix)) return null
        val stamp = STAMP.find(name.substring(plan.phonePrefix.length)) ?: return null
        val (y, mo, d, h, mi) = stamp.destructured
        val calendar = Calendar.getInstance(zone)
        calendar.clear()
        calendar.set(y.toInt(), mo.toInt() - 1, d.toInt(), h.toInt(), mi.toInt())
        return calendar.timeInMillis
    }

    /**
     * How a backup's name in the phone's folder writes when it was taken,
     * after the ledger's prefix ([takenAt]); made once, not per name.
     */
    private val STAMP = Regex("^(\\d{4})(\\d{2})(\\d{2})-(\\d{2})(\\d{2})")

    /** How Drive writes when a file last changed ([driveTime]). */
    private val DRIVE_TIME = Regex("^(\\d{4})-(\\d{2})-(\\d{2})T(\\d{2}):(\\d{2}):(\\d{2})(?:\\.(\\d{1,9}))?Z$")

    /** When Drive says a file last changed ([text], RFC 3339 in UTC, as Drive writes it); null when it is not so written. */
    fun driveTime(text: String): Long? {
        val m = DRIVE_TIME.find(text) ?: return null
        val v = m.groupValues
        val calendar = Calendar.getInstance(TimeZone.getTimeZone("UTC"))
        calendar.clear()
        calendar.set(v[1].toInt(), v[2].toInt() - 1, v[3].toInt(), v[4].toInt(), v[5].toInt(), v[6].toInt())
        return calendar.timeInMillis + v[7].padEnd(3, '0').take(3).toInt()
    }

    /** How many of a backup's first bytes say how long its header is: an 8-byte mark, then the length in 4. */
    const val HEAD_START = 12

    /**
     * The most a header may be read of, 1 MiB (`LedgerBackup.mostHeader`,
     * held to it by kotlin_mirrors_test): past the longest a valid one can
     * be, a keyring of 256 Ki characters at most 2 bytes each once quoted.
     */
    private const val MOST_HEADER = 1_048_576

    /**
     * The length of the header a backup's first [HEAD_START] bytes,
     * [leading], announce; null when they are not a backup's start
     * (`LedgerBackup.headerOf` reads them the same way).
     */
    fun headerLength(leading: ByteArray): Int? {
        if (leading.size < HEAD_START || String(leading, 0, 8, Charsets.US_ASCII) != MAGIC) return null
        var length = 0L
        for (i in 8 until HEAD_START) length = (length shl 8) or (leading[i].toLong() and 0xffL)
        return if (length in 1..MOST_HEADER.toLong()) length.toInt() else null
    }

    /**
     * The revision and lineage ([lineageIn]) a backup's first bytes,
     * [leading], name in its header; null when they are not the header of
     * a backup the app reads: of its format, of a version it reads
     * ([readable], handed over: `BackupHeader.readable`), as
     * `BackupHeader.parse` asks, so both sides read alike
     * the backups of a later version.
     */
    fun markIn(leading: ByteArray, readable: Set<Int>): Pair<Int, String?>? {
        val header = headerIn(leading) ?: return null
        if (Regex("\"format\":\"([^\"]*)\"").find(header)?.groupValues?.get(1) != FORMAT) return null
        if (versionIn(header) !in readable) return null
        val revision = Regex("\"revision\":(\\d+)").find(header)?.groupValues?.get(1)?.toIntOrNull() ?: return null
        return revision to lineageIn(leading)
    }

    /** The version the header's text [header] names; null when it names none. */
    fun versionIn(header: String): Int? = VERSION.find(header)?.groupValues?.get(1)?.toIntOrNull()

    private val VERSION = Regex("\"version\":(\\d+)")

    /** What a backup's header names as its format (`BackupHeader.format`). */
    private const val FORMAT = "ExpenseTracker-backup"

    /**
     * The header versions read for a ready.json of v4 or before, which
     * handed none over: the app's when ready.json v5 came. Such a
     * ready.json was left by that app, of a backup it wrote.
     */
    val V4_READABLE = setOf(3, 4, 5)

    /**
     * The header versions to read, from those ready.json [handed] over:
     * none (a ready.json of v4 or before) or an empty set (damaged, or
     * handed over wrong) read as [V4_READABLE]. Read as nothing readable,
     * every copy just written would be taken for one that does not read
     * back and deleted, and every old one kept for good.
     */
    fun readableOf(handed: Set<Int>?): Set<Int> = if (handed.isNullOrEmpty()) V4_READABLE else handed

    /**
     * The lineage a backup's first bytes, [leading], name at the end of its
     * header's backupId (`BookLineage.inId`); null when they name none.
     */
    fun lineageIn(leading: ByteArray): String? {
        val header = headerIn(leading) ?: return null
        val id = Regex("\"backupId\":\"([^\"\\\\]*)\"").find(header)?.groupValues?.get(1) ?: return null
        val at = id.lastIndexOf(LINEAGE_MARK)
        if (at < 0) return null
        return id.substring(at + 1).takeIf { LINEAGE.matches(it) }
    }

    /** What comes between a backup's own id and its lineage (`BookLineage.mark`). */
    private const val LINEAGE_MARK = '~'

    /** How a lineage is written (`BookLineage`): base 36, at most 12 digits. */
    private val LINEAGE = Regex("^[0-9a-z]{1,12}$")

    /** The header a backup's first bytes, [leading], hold, as text; null when they do not hold it all. */
    private fun headerIn(leading: ByteArray): String? {
        val length = headerLength(leading) ?: return null
        if (leading.size < HEAD_START + length) return null
        return String(leading, HEAD_START, length, Charsets.UTF_8)
    }

    /** How a backup starts (`LedgerBackup._magic`). */
    private const val MAGIC = "ETV2BK3\n"

    /** The backup just written into the phone's folder did not read back as the one written. */
    class CopyUnread : IllegalStateException("CopyUnread")

    /**
     * Keeps the copy just [written] only when it reads back, by [markOf],
     * as the backup of [mark], its revision and lineage (as the
     * app's `PhoneBackup` reads it back); one that does
     * not is taken away with [delete] and [CopyUnread] thrown: tried
     * again and again, it never leaves copy after copy. A
     * copy that cannot be taken away is still said unread.
     */
    fun <I> readBack(written: I, mark: Pair<Int, String?>, markOf: (I) -> Pair<Int, String?>?, delete: (I) -> Unit) {
        if (markOf(written) == mark) return
        val unread = CopyUnread()
        try {
            delete(written)
        } catch (e: Exception) {
            unread.addSuppressed(e)
        }
        throw unread
    }

    /**
     * The days, weeks and months handed over to keep ([Handed]); from a
     * ready.json of v2, left before the app was updated, which handed a
     * count alone ([keep]), the app's own 7, 4 and 6 (`BackupKeeping`);
     * null when none is handed.
     */
    fun keeping(keepDays: Int?, keepWeeks: Int?, keepMonths: Int?, keep: Int?): Triple<Int, Int, Int>? = when {
        keepDays != null && keepWeeks != null && keepMonths != null -> Triple(keepDays, keepWeeks, keepMonths)
        keepDays == null && keepWeeks == null && keepMonths == null && keep != null ->
            Triple(V2_KEEP_DAYS, V2_KEEP_WEEKS, V2_KEEP_MONTHS)
        else -> null
    }

    // What a v2 count is kept as: the app's numbers when ready.json v3 came.
    private const val V2_KEEP_DAYS = 7
    private const val V2_KEEP_WEEKS = 4
    private const val V2_KEEP_MONTHS = 6

    /**
     * The last delivery to a place, time to revision: the later of the
     * app's ([handedAt]) and this job's ([hereAt]), of those not after
     * [now]. One noted after now was noted by a clock set wrong:
     * taken, it would make a backup due at every run, as
     * `Outbox` does not take one either.
     */
    fun lastOf(now: Long, handedAt: Long?, handedRevision: Int?, hereAt: Long?, hereRevision: Int?): Pair<Long?, Int?> {
        val handed = handedAt?.takeIf { it <= now }
        val here = hereAt?.takeIf { it <= now }
        return when {
            here != null && (handed == null || here > handed) -> here to hereRevision
            handed != null -> handed to handedRevision
            else -> null to null
        }
    }

    /**
     * Everything listed, page by page: [page] gives a page's items and
     * the token of the next (null or empty after the last), from the
     * token given (null for the first); at most [most] pages, as the app
     * reads Drive (`DriveBackup.list`). With them, whether that is all:
     * false when a page after the last one read was left.
     */
    fun <T> allPages(most: Int, page: (String?) -> Pair<List<T>, String?>): Pair<List<T>, Boolean> {
        val all = mutableListOf<T>()
        var token: String? = null
        for (read in 0 until most) {
            val (items, next) = page(token)
            all.addAll(items)
            if (next.isNullOrEmpty()) return all to true
            token = next
        }
        return all to false
    }
}
