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
     * months, COR-06, in each of the [fullLines] latest lineages, and the
     * newest of each of the [mostLines] latest, WP4-B3), the
     * phone folder's two rhythms and Drive's (milliseconds), the name this
     * backup takes in the phone's folder and how this ledger's names start
     * and end there, and the Drive folder's name.
     */
    data class Handed(
        val keepDays: Int,
        val keepWeeks: Int,
        val keepMonths: Int,
        val fullLines: Int,
        val mostLines: Int,
        val daily: Long,
        val weekly: Long,
        val drive: Long,
        val phoneName: String,
        val phonePrefix: String,
        val suffix: String,
        val driveFolder: String,
    ) {
        /** The phone folder's rhythm the person chose. */
        fun phoneEvery(daily: Boolean): Long = if (daily) this.daily else weekly
    }

    /**
     * Whether a backup of [revision] is due at [now]: none was made yet,
     * or the last one, at [last] of [lastRevision], is at least [every]
     * old and the ledger changed since. One noted after [now] was noted by
     * a clock set wrong (COR-02): it is due at once, and noting it puts the
     * time right, as `BackupRules.due` says.
     */
    fun due(now: Long, last: Long?, lastRevision: Int?, revision: Int, every: Long): Boolean =
        last == null || last > now || (now - last >= every && lastRevision != revision)

    /**
     * Delivers to [places] in turn, writing down what was noted ([noted])
     * with [write] after each and however the run ends: a run stopped (or
     * failing) at a later place still keeps that an earlier one received
     * the backup, so it is not copied there again (review 26). It is
     * written only when it changed since the last write, [written] being
     * what is there already (null for nothing): a run that delivers
     * nothing writes nothing (review 28). A failure to write down after a
     * place that already failed, or was stopped, never takes that one's
     * place: it is added to it as suppressed, so a stop still ends the
     * run as a stop (review 28).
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
                keep()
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

    /** The code of a failure with no name of its own to give. */
    const val UNKNOWN = "Unknown"

    /**
     * What the app's error log is told of a failure, as a code in plain
     * ASCII: [FOLDER_DENIED] for the folder refusing, Drive's status when
     * Drive refused, and otherwise the failure's type alone. Never its
     * message, which can quote a server or name a file or an account
     * (review 33); the app turns none of it into words of its own.
     */
    fun problemOf(cause: Throwable): String = when {
        cause is FolderDenied -> FOLDER_DENIED
        cause is DriveUploader.Refused && cause.status > 0 -> "Refused HTTP ${cause.status}"
        else -> cause.javaClass.simpleName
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
     * tells them (WP4-B3): kept by the lineage of the book each holds, in
     * which the higher revision is the newer whatever the clock said
     * (COR-02). Each of the [Handed.mostLines] latest lineages ([current]
     * first, then by their newest backup's time) keeps its newest; the
     * [Handed.fullLines] latest also the newest of each of the last
     * [Handed.keepDays] days, [Handed.keepWeeks] weeks (Monday to Sunday)
     * and [Handed.keepMonths] months, on their own. Those written before
     * backups carried a lineage keep their newest, by time, and the days,
     * weeks and months [current] leaves free; those unread keep their
     * newest and days, weeks and months of their own. Never one [kept]
     * says is to stay (the one just written). Without [current], the
     * lineage of the one [kept] keeps.
     */
    fun <T> beyond(
        backups: List<Kept<T>>,
        plan: Handed,
        current: String? = null,
        kept: (T) -> Boolean = { false },
    ): List<T> {
        val lines = LinkedHashMap<String, MutableList<Placed<T>>>()
        val before = mutableListOf<Placed<T>>()
        val unread = mutableListOf<Placed<T>>()
        backups.forEachIndexed { i, b ->
            val placed = Placed(i, b)
            val lineage = b.lineage
            when {
                b.revision == null -> unread.add(placed)
                lineage != null -> lines.getOrPut(lineage) { mutableListOf() }.add(placed)
                else -> before.add(placed)
            }
        }
        val now = current
            ?: backups.firstOrNull { it.revision != null && it.lineage != null && kept(it.item) }?.lineage
        val gone = mutableListOf<T>()
        val shared = Buckets()
        rankOf(lines, now).forEachIndexed { rank, lineage ->
            val line = lines.getValue(lineage).sortedWith(byRevision())
            if (rank < plan.fullLines) {
                keep(line, if (lineage == now) shared else Buckets(), plan, kept, gone)
            } else {
                line.forEachIndexed { j, b ->
                    if (!(kept(b.backup.item) || (j == 0 && rank < plan.mostLines))) gone.add(b.backup.item)
                }
            }
        }
        keep(before.sortedWith(byTime()), if (now != null && now in lines) shared else Buckets(), plan, kept, gone)
        keep(unread.sortedWith(byTime()), Buckets(), plan, kept, gone)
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
     * The lineages of [lines] in the order they are kept in: [current]
     * first, then by the time of their newest backup, the latest first
     * (by name when two have the same).
     */
    private fun <T> rankOf(lines: Map<String, List<Placed<T>>>, current: String?): List<String> {
        fun newest(lineage: String): Long = lines.getValue(lineage).maxOf { it.backup.at }
        return lines.keys.sortedWith { a, b ->
            when {
                a == current -> if (b == current) 0 else -1
                b == current -> 1
                else -> newest(b).compareTo(newest(a)).takeIf { it != 0 } ?: a.compareTo(b)
            }
        }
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
        compareByDescending<Placed<T>> { it.backup.revision ?: 0 }.then(byTime())

    /** Newest first by time, then as handed. */
    private fun <T> byTime(): Comparator<Placed<T>> =
        compareByDescending<Placed<T>> { it.backup.at }.thenBy { it.index }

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

    /**
     * How many lineages keep days, weeks and months of their own, and how
     * many their newest, as handed over ([Handed.fullLines],
     * [Handed.mostLines]); from a ready.json before v4, which handed
     * none, the app's own 2 and 8 (`BackupKeeping`, WP4-B3).
     */
    fun lines(fullLines: Int?, mostLines: Int?): Pair<Int, Int> =
        (fullLines ?: V3_FULL_LINES) to (mostLines ?: V3_MOST_LINES)

    // What a plan before v4 is kept as: the app's numbers when v4 came.
    private const val V3_FULL_LINES = 2
    private const val V3_MOST_LINES = 8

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
     * just written, of the book's lineage [lineage]. Other files, and
     * other ledgers' backups, are never among them.
     */
    fun beyondKept(files: List<FolderBackup>, plan: Handed, lineage: String?, written: String): List<String> =
        beyond(
            files.filter { isOurs(it.name, plan) }
                .map { Kept(it.id, it.revision, takenAt(it.name, plan) ?: it.modified, it.lineage) },
            plan,
            lineage,
        ) { it == written }

    /** When a backup named [name] in the phone's folder was taken, by its name (yyyyMMdd-HHmm, the phone's clock); null without one. */
    fun takenAt(name: String, plan: Handed, zone: TimeZone = TimeZone.getDefault()): Long? {
        if (!name.startsWith(plan.phonePrefix)) return null
        val stamp = Regex("^(\\d{4})(\\d{2})(\\d{2})-(\\d{2})(\\d{2})")
            .find(name.substring(plan.phonePrefix.length)) ?: return null
        val (y, mo, d, h, mi) = stamp.destructured
        val calendar = Calendar.getInstance(zone)
        calendar.clear()
        calendar.set(y.toInt(), mo.toInt() - 1, d.toInt(), h.toInt(), mi.toInt())
        return calendar.timeInMillis
    }

    /** When Drive says a file last changed ([text], RFC 3339 in UTC, as Drive writes it); null when it is not so written. */
    fun driveTime(text: String): Long? {
        val m = Regex("^(\\d{4})-(\\d{2})-(\\d{2})T(\\d{2}):(\\d{2}):(\\d{2})(?:\\.(\\d{1,9}))?Z$")
            .find(text) ?: return null
        val v = m.groupValues
        val calendar = Calendar.getInstance(TimeZone.getTimeZone("UTC"))
        calendar.clear()
        calendar.set(v[1].toInt(), v[2].toInt() - 1, v[3].toInt(), v[4].toInt(), v[5].toInt(), v[6].toInt())
        return calendar.timeInMillis + v[7].padEnd(3, '0').take(3).toInt()
    }

    /** How many of a backup's first bytes say how long its header is: an 8-byte mark, then the length in 4. */
    const val HEAD_START = 12

    /** The most a header may be read of, 1 MiB: past any keyring's. */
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

    /** The revision a backup's first bytes, [leading], name in its header; null when they do not. */
    fun revisionIn(leading: ByteArray): Int? {
        val header = headerIn(leading) ?: return null
        return Regex("\"revision\":(\\d+)").find(header)?.groupValues?.get(1)?.toIntOrNull()
    }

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

    /** The backup just written into the phone's folder did not read back as the one written (PRF-07). */
    class CopyUnread : IllegalStateException("CopyUnread")

    /**
     * Keeps the copy just [written] only when it reads back, by
     * [revisionOf], as the backup of [revision] (PRF-07); one that does
     * not is taken away with [delete] and [CopyUnread] thrown: tried
     * again and again, it never leaves copy after copy (review 119). A
     * copy that cannot be taken away is still said unread.
     */
    fun <I> readBack(written: I, revision: Int, revisionOf: (I) -> Int?, delete: (I) -> Unit) {
        if (revisionOf(written) == revision) return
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
     * count alone ([keep]), the app's own 7, 4 and 6 (`BackupKeeping`,
     * review 119); null when none is handed.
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
     * [now]. One noted after now was noted by a clock set wrong (COR-02):
     * taken, it would make a backup due at every run (review 119), as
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
     * reads Drive (`DriveBackup.list`).
     */
    fun <T> allPages(most: Int, page: (String?) -> Pair<List<T>, String?>): List<T> {
        val all = mutableListOf<T>()
        var token: String? = null
        for (read in 0 until most) {
            val (items, next) = page(token)
            all.addAll(items)
            if (next.isNullOrEmpty()) break
            token = next
        }
        return all
    }
}
