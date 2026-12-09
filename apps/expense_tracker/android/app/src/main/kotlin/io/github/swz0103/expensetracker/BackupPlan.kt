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
     * months, COR-06), the
     * phone folder's two rhythms and Drive's (milliseconds), the name this
     * backup takes in the phone's folder and how this ledger's names start
     * and end there, and the Drive folder's name.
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

    /** A backup as the keeping rules see it (backup_keeping.dart): [revision] null when unread. */
    data class Kept<T>(val item: T, val revision: Int?, val at: Long)

    /**
     * Of [backups], those to let go, as the app's `BackupKeeping.beyond`
     * tells them: in each line ([lineOf]) on its own, the newest stays,
     * and the newest of each of the last [Handed.keepDays] days,
     * [Handed.keepWeeks] weeks (Monday to Sunday) and [Handed.keepMonths]
     * months; never one [kept] says is to stay (the one just written).
     * Which is newer is told by the revision each holds before the phone's
     * clock ([inOrder], COR-02). The backups from before a restore of an
     * older book keep their own (review 119): never all let go for those
     * of the book restored.
     */
    fun <T> beyond(
        backups: List<Kept<T>>,
        current: Int,
        plan: Handed,
        kept: (T) -> Boolean = { false },
    ): List<T> {
        val lines = HashMap<Int, Line>()
        val gone = mutableListOf<T>()
        for (b in inOrder(backups, current)) {
            val key = lineOf(b.revision, current)
            val first = key !in lines
            val seen = lines.getOrPut(key) { Line() }
            val day = dayOf(b.at)
            // Each taken in turn, whatever came before.
            val byDay = take(seen.days, day, plan.keepDays)
            val byWeek = take(seen.weeks, weekOf(day), plan.keepWeeks)
            val byMonth = take(seen.months, monthOf(b.at), plan.keepMonths)
            if (!(first || kept(b.item) || byDay || byWeek || byMonth)) gone.add(b.item)
        }
        return gone
    }

    /** The days, weeks and months a line of backups has taken. */
    private class Line {
        val days = HashSet<Long>()
        val weeks = HashSet<Long>()
        val months = HashSet<Int>()
    }

    private fun <K> take(seen: MutableSet<K>, bucket: K, most: Int): Boolean =
        seen.size < most && seen.add(bucket)

    /**
     * The line a backup of [revision] is kept in (`BackupKeeping.lineOf`):
     * 0 for the book as it is now ([current] or before), 1 for one unread,
     * 2 for one from before a restore of an older book.
     */
    fun lineOf(revision: Int?, current: Int): Int = when {
        revision == null -> 1
        revision > current -> 2
        else -> 0
    }

    /**
     * [backups] newest first: those of the book as it is now (a revision
     * up to [current]) by revision, then those whose revision is unread by
     * their time, then those of a revision past [current], left from
     * before a restore of an older book, by revision.
     */
    fun <T> inOrder(backups: List<Kept<T>>, current: Int): List<Kept<T>> =
        backups.sortedWith(
            compareBy<Kept<T>> { lineOf(it.revision, current) }
                .thenByDescending { it.revision ?: 0 }
                .thenByDescending { it.at },
        )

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

    /** A file in the phone's folder: its id and name, the revision its header names (null unread) and its last change. */
    data class FolderBackup(val id: String, val name: String, val revision: Int?, val modified: Long)

    /** Whether [name] is one of this ledger's backups in the phone's folder. */
    fun isOurs(name: String, plan: Handed): Boolean =
        name.startsWith(plan.phonePrefix) && name.endsWith(plan.suffix)

    /**
     * Of the files in the phone's folder, the ids of this ledger's
     * ([isOurs]) beyond those kept ([beyond]); never [written], the one
     * just written, of [revision]. Other files, and other ledgers'
     * backups, are never among them.
     */
    fun beyondKept(files: List<FolderBackup>, plan: Handed, revision: Int, written: String): List<String> =
        beyond(
            files.filter { isOurs(it.name, plan) }
                .map { Kept(it.id, it.revision, takenAt(it.name, plan) ?: it.modified) },
            revision,
            plan,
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
        val length = headerLength(leading) ?: return null
        if (leading.size < HEAD_START + length) return null
        val header = String(leading, HEAD_START, length, Charsets.UTF_8)
        return Regex("\"revision\":(\\d+)").find(header)?.groupValues?.get(1)?.toIntOrNull()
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
