package io.github.swz0103.expensetracker

import android.content.ContentResolver
import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.util.Base64
import android.util.Log
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Delivers the backup the app left in `outbox/` when it was last left
 * (lib/src/features/backup/model/outbox.dart) to the phone's folder and
 * Google Drive, when one is due by the chosen rhythm, without the app
 * being opened. The backup is already encrypted: this job never has the
 * ledger's key. It reads what the app hands it of the settings in
 * background.json (the phone folder sealed, by its id), which only the app writes, and notes what it delivered, and what went wrong, in
 * `outbox/delivered.json`, which the app reads when next opened.
 *
 * WorkManager runs it about every six hours while the battery is not low,
 * and again after a restart; with Drive linked, only once there is a
 * network ([BackgroundWork]). Drive gets a backup a day when the ledger
 * changed: the ledger alone on any network, or, with the receipt photos,
 * only on Wi-Fi or another network that costs nothing per byte while the
 * person keeps `photosOnWifi` on, as the app does. An upload cut short
 * goes on from where it stopped at the next run ([DriveUploader]); a run
 * the network cut short is tried again after a growing wait, and only
 * after [BackgroundWork.RETRIES] of them is it noted as failed.
 * The upload goes in parts; a run WorkManager stops ends between two, or
 * in the folder copy, and is run again later, having written down only
 * what the places before received (a folder copy made before a stop in
 * the Drive upload is not made again); and only
 * one run works at a time, so a stopped one still finishing and the next
 * never share an upload or the outbox.
 */
class BackupWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result = RUNS.run(whenBusy = Result.retry()) {
        try {
            if (deliver()) Result.retry() else Result.success()
        } catch (e: BackgroundWork.Stopped) {
            Result.retry()
        } catch (e: InterruptedException) {
            // Whoever interrupted the thread still learns of it.
            Thread.currentThread().interrupt()
            Result.retry()
        } catch (e: Exception) {
            // Tried again at the next run.
            note(e)
            Result.success()
        }
    }

    /**
     * Notes for the app why the whole run failed, by its kind alone
     * ([BackupPlan.problemOf]); what cannot be noted there is left to the
     * phone's own log.
     */
    private fun note(e: Exception) {
        val file = File(File(applicationContext.filesDir, AppFiles.OUTBOX), AppFiles.OUTBOX_DELIVERED)
        try {
            val delivered = read(file) ?: JSONObject()
            val problems = delivered.optJSONObject("problems") ?: JSONObject()
            problems.put(RUN, problem(System.currentTimeMillis(), e))
            save(file, delivered.put("problems", problems).toString())
        } catch (unsaved: Exception) {
            Log.w(TAG, "a run failed and is not noted: ${BackupPlan.problemOf(BackgroundWork.causeOf(e))}")
        }
    }

    /** Ends the run where it is when WorkManager stopped it. */
    private fun stopIfAsked() {
        if (isStopped) throw BackgroundWork.Stopped()
    }

    /** A stop or an interruption ends the run; it is no failure of a place. */
    private fun passOn(e: Exception) {
        if (e is BackgroundWork.Stopped || e is InterruptedException) throw e
    }

    /**
     * The rules the app handed over with the backup; null from an app that
     * handed none.
     */
    private fun handed(json: JSONObject?): BackupPlan.Handed? = try {
        json?.let {
            fun whole(name: String): Int? = if (it.has(name)) it.getInt(name) else null
            BackupPlan.Handed(
                // From a ready.json of v8 on.
                keepMost = whole("keepMost"),
                keepOthers = whole("keepOthers") ?: 0,
                daily = it.getLong("daily"),
                weekly = it.getLong("weekly"),
                drive = it.getLong("drive"),
                phoneName = it.getString("phoneName"),
                phonePrefix = it.getString("phonePrefix"),
                suffix = it.getString("suffix"),
                driveFolder = it.getString("driveFolder"),
                // From a ready.json of v5 on; none, or none named, as v4.
                readable = BackupPlan.readableOf(
                    if (it.has("readable")) versions(it.getJSONArray("readable")) else null,
                ),
            )
        }
    } catch (e: Exception) {
        null
    }

    /** The versions of [array]: whole numbers, or it throws; none named is logged. */
    private fun versions(array: JSONArray): Set<Int> =
        (0 until array.length()).map { array.getInt(it) }.toSet().also {
            if (it.isEmpty()) Log.w(TAG, "no readable version handed over: read as v4")
        }

    private fun read(file: File): JSONObject? = try {
        if (file.exists()) JSONObject(file.readText()) else null
    } catch (e: Exception) {
        null
    }

    /** Delivers what is due; true when a delivery the network cut short is to be tried again soon. */
    private fun deliver(): Boolean {
        val files = applicationContext.filesDir
        val outbox = File(files, AppFiles.OUTBOX)
        // What the app handed over of its settings (BackgroundPlan.plan).
        val settings = read(File(files, AppFiles.BACKGROUND)) ?: return false
        val ready = read(File(outbox, AppFiles.OUTBOX_READY)) ?: return false
        // Without the app's rules nothing is delivered: the app hands them
        // over again when next opened (Outbox.prepare).
        val plan = handed(ready.optJSONObject("plan")) ?: return false
        val waiting = BackupPlan.Waiting(
            file = ready.optString("file").ifEmpty { null },
            photos = if (ready.has("photos")) ready.getBoolean("photos") else null,
            driveFile = ready.optString("driveFile").ifEmpty { null },
        )

        // The photos its file names, for this job to add; none from an app
        // before v7, whose file held them.
        val photoFiles = ready.optJSONArray("photoFiles") ?: JSONArray()
        val photos = (0 until photoFiles.length()).map(photoFiles::getJSONArray).map {
            BackupParcel.Photo(it.getString(0), it.getLong(1))
        }

        // The backup a place takes; written again by the app when
        // there is none.
        fun copy(withPhotos: Boolean): BackupParcel {
            val file = waiting.copy(withPhotos)?.let { File(outbox, it) }?.takeIf { it.exists() }
                ?: throw BackupPlan.CopyMissing()
            return BackupParcel(file, if (withPhotos) photos else emptyList(), File(files, AppFiles.RECEIPTS))
        }

        val revision = ready.getInt("revision")
        val ledger = ready.getString("ledger")
        // The history of the book the backup holds; none from an
        // app before v4, whose backups carried none.
        val lineage = ready.optString("lineage").ifEmpty { null }
        // The key epoch it is sealed with; not said by an app before v8.
        val epoch = if (ready.has("epoch")) ready.getInt("epoch") else null
        val kept = read(File(outbox, AppFiles.OUTBOX_DELIVERED))
        val delivered = kept ?: JSONObject()
        val problems = delivered.optJSONObject("problems") ?: JSONObject()
        // What the file holds now: written again only once it differs.
        val asKept = kept?.toString()
        problems.remove(RUN)
        delivered.put("problems", problems)
        val now = System.currentTimeMillis()

        // The last delivery of this ledger the app (in [handed]) or this
        // job made there, of those not after now; of the job's, only one
        // made to the place as it is now ([same]).
        fun last(place: String, handed: JSONObject, same: (JSONObject) -> Boolean): Pair<Long?, Int?> {
            val time = if (handed.isNull("at")) null else handed.optLong("at")
            val made = if (handed.isNull("revision")) null else handed.optInt("revision")
            val here = delivered.optJSONObject(place)?.takeIf {
                it.optString("ledger") == ledger && same(it)
            }
            return BackupPlan.lastOf(now, time, made, here?.getLong("at"), here?.getInt("revision"))
        }

        var phoneHas = true
        var driveHas = true
        var again = false
        fun toPhone() {
            val phone = settings.optJSONObject("phone") ?: return
            // The folder is never written down here: only its id says
            // where a delivery went.
            val folderId = phone.getString("id")
            val (at, made) = last("phone", phone) { it.optString("folder") == folderId }
            val every = plan.phoneEvery(phone.optBoolean("daily"))
            if (BackupPlan.due(now, at, made, revision, every)) {
                stopIfAsked()
                try {
                    val tree = openFolder(phone.getString("folder"))
                    val mark = revision to lineage
                    // The folder always takes the photos.
                    val written = toFolder(tree, copy(withPhotos = true), plan, mark)
                    delivered.put("phone", entry(now, revision, ledger).put("folder", folderId))
                    problems.remove("phone")
                    tidy(tree, written, mark, plan, folderId, keptOf(delivered.optJSONObject(MARKS)))
                        ?.let { delivered.put(MARKS, jsonOf(it)) }
                } catch (e: Exception) {
                    passOn(e)
                    phoneHas = false
                    problems.put("phone", problem(now, e))
                }
            } else {
                phoneHas = made == revision
            }
        }

        fun toDrive() {
            // Handed over only while Drive is linked.
            val drive = settings.optJSONObject("drive") ?: return
            val since = if (drive.isNull("since")) null else drive.optLong("since")
            val (at, made) = last("drive", drive) { BackupPlan.sinceLinked(now, since, it.getLong("at")) }
            // As chosen now; handed over by an app before that, as it was
            // when the backup was written.
            val withPhotos = drive.optBoolean("photos", ready.optBoolean("drivePhotos", true))
            // On unless turned off.
            val onWifi = drive.optBoolean("photosOnWifi", true)
            if (!BackupPlan.due(now, at, made, revision, plan.drive)) {
                driveHas = made == revision
            } else if (withPhotos && onWifi && !unmetered()) {
                driveHas = false
            } else if (waiting.photos == null && waiting.copy(withPhotos) == null) {
                // Left by an older app, which did not say whether it holds
                // the photos: written again when the app is next left.
                driveHas = false
            } else {
                stopIfAsked()
                try {
                    DriveUploader(applicationContext, plan) { isStopped }
                        .upload(
                            copy(withPhotos),
                            DriveUploader.Marks(ledger, lineage, revision, epoch),
                            UploadSession.In(File(outbox, UploadSession.FILE)),
                        )
                    delivered.put("drive", entry(now, revision, ledger))
                    problems.remove("drive")
                } catch (e: Exception) {
                    passOn(e)
                    driveHas = false
                    if (BackgroundWork.retries(e, runAttemptCount)) {
                        again = true
                    } else {
                        problems.put("drive", problem(now, e))
                    }
                }
            }
        }

        // What each place received is written down before the next, and
        // however the run ends: a stop during the Drive upload keeps that
        // the folder already has this backup. Only what changed is
        // written; a stop stays a stop when the writing fails too.
        BackupPlan.inTurn(
            listOf(::toPhone, ::toDrive),
            noted = { delivered.toString() },
            written = asKept,
        ) { save(File(outbox, AppFiles.OUTBOX_DELIVERED), it) }
        // Every place holds it: nothing waits here any more, unless the
        // app left a newer one meanwhile.
        if (phoneHas && driveHas) {
            val file = File(outbox, AppFiles.OUTBOX_READY)
            if (read(file)?.toString() == ready.toString()) file.delete()
            listOfNotNull(waiting.file, waiting.driveFile).forEach { File(outbox, it).delete() }
        }
        return again
    }

    private fun entry(at: Long, revision: Int, ledger: String) =
        JSONObject().put("at", at).put("revision", revision).put("ledger", ledger)

    /** What went wrong, as the app's error log shows it: under Play services' wrapping. */
    private fun problem(at: Long, e: Exception): JSONObject =
        JSONObject().put("at", at).put("message", BackupPlan.problemOf(BackgroundWork.causeOf(e)))

    /**
     * The phone folder the app sealed for this job ([QuickSeal]); one that
     * no longer opens (the key gone) is a folder to choose again.
     */
    private fun openFolder(sealed: String): Uri {
        val open = try {
            QuickSeal.open(
                Base64.decode(sealed, Base64.DEFAULT),
                QuickSeal.FOLDER_CONTEXT.toByteArray(Charsets.UTF_8),
            )
        } catch (e: Exception) {
            // Damaged, or sealed by a key since replaced.
            null
        } ?: throw BackupPlan.FolderDenied()
        return Uri.parse(String(open, Charsets.UTF_8))
    }

    /**
     * Writes the backup of [mark], its revision and lineage, into [tree]
     * and reads it back as that one ([BackupPlan.readBack]); the new
     * file's id.
     */
    private fun toFolder(
        tree: Uri,
        backup: BackupParcel,
        plan: BackupPlan.Handed,
        mark: Pair<Int, String?>,
    ): String {
        val resolver = applicationContext.contentResolver
        if (!FolderFiles.allowed(resolver, tree)) throw BackupPlan.FolderDenied()
        val written = FolderFiles.write(resolver, tree, plan.phoneName, backup::open) { isStopped }
        BackupPlan.readBack(
            written,
            mark,
            { markOf(resolver, tree, it, plan.readable) },
        ) { FolderFiles.delete(resolver, tree, it) }
        return written
    }

    /**
     * Keeps of this ledger's backups in the folder of [folderId] those the
     * plan keeps, now that [written] is there, told apart by the lineage
     * and revision each holds: those [kept] holds of the files unchanged
     * since, the others read ([FolderMarks.prune]). Returns what to keep
     * of them for the next run. The backup is there whatever comes of
     * this: a failure is left to the next one (null).
     */
    private fun tidy(
        tree: Uri,
        written: String,
        mark: Pair<Int, String?>,
        plan: BackupPlan.Handed,
        folderId: String,
        kept: FolderMarks.Kept?,
    ): FolderMarks.Kept? {
        val resolver = applicationContext.contentResolver
        return try {
            FolderMarks.prune(
                written,
                mark,
                plan,
                folderId,
                kept,
                listed = {
                    val listing = FolderFiles.list(resolver, tree)
                    val files = listing.files.map { BackupPlan.FolderBackup(it.id, it.name, null, it.modified) }
                    FolderMarks.Listed(files, listing.whole)
                },
                markOf = { markOf(resolver, tree, it, plan.readable) },
            ) { FolderFiles.delete(resolver, tree, it) }
        } catch (e: Exception) {
            passOn(e)
            Log.w(TAG, "older copies were not let go: ${BackupPlan.problemOf(e)}")
            null
        }
    }

    /** The headers [FolderMarks] kept, as delivered.json holds them; null for none, or any damage. */
    private fun keptOf(json: JSONObject?): FolderMarks.Kept? = try {
        json?.takeIf { it.optBoolean(WHOLE) }?.let {
            val files = it.getJSONObject("files")
            FolderMarks.Kept(
                it.getString("folder"),
                it.getJSONArray("readable").let { read -> (0 until read.length()).map(read::getInt).toSet() },
                files.keys().asSequence().associateWith { id ->
                    val known = files.getJSONObject(id)
                    FolderMarks.Known(
                        known.getLong("modified"),
                        known.getInt("revision"),
                        if (known.isNull("lineage")) null else known.getString("lineage"),
                    )
                },
            )
        }
    } catch (e: Exception) {
        null
    }

    /** [kept] as delivered.json holds it ([keptOf]). */
    private fun jsonOf(kept: FolderMarks.Kept): JSONObject {
        val files = JSONObject()
        for ((id, known) in kept.files.toSortedMap()) {
            files.put(
                id,
                JSONObject()
                    .put("modified", known.modified)
                    .put("revision", known.revision)
                    .put("lineage", known.lineage ?: JSONObject.NULL),
            )
        }
        return JSONObject()
            .put(WHOLE, true)
            .put("folder", kept.folder)
            .put("readable", JSONArray(kept.readable.sorted()))
            .put("files", files)
    }

    /**
     * The revision and lineage the header of the folder's file [id] names,
     * of a version in [readable]; null when it is not read, or when the
     * file is not there to its end (the lineage null for one written
     * before backups carried it).
     */
    private fun markOf(resolver: ContentResolver, tree: Uri, id: String, readable: Set<Int>): Pair<Int, String?>? = try {
        val start = FolderFiles.head(resolver, tree, id, BackupPlan.HEAD_START)
        BackupPlan.headerLength(start)?.let {
            val leading = FolderFiles.head(resolver, tree, id, BackupPlan.HEAD_START + it)
            BackupPlan.markIn(leading, readable)
        }?.takeIf { FolderFiles.whole(resolver, tree, id) }
    } catch (e: Exception) {
        // Unread: never let go for it.
        null
    }

    private fun unmetered(): Boolean {
        val manager =
            applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val capabilities = manager.getNetworkCapabilities(manager.activeNetwork) ?: return false
        return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
    }

    /** Written beside, then renamed over: the app never reads half a file; throws when it was not. */
    private fun save(file: File, text: String) {
        val beside = File(file.parentFile, "${file.name}.${System.nanoTime()}.new")
        if (!file.replaceSynced(text, beside)) throw BackupPlan.NotNoted()
    }

    companion object {
        private const val NAME = "backups"
        private const val TAG = "BackupWorker"

        /** Where delivered.json keeps the folder's headers read ([FolderMarks]); the app reads past it. */
        private const val MARKS = "marks"

        /**
         * What [MARKS] says of itself: each file in it was there to its
         * end. Without it, as an older app wrote them, all are read again.
         */
        private const val WHOLE = "whole"

        /** What delivered.json keeps a problem of the run itself under, no one place's (`DeliveryPlace.run`). */
        private const val RUN = "run"

        /** One run at a time in this process. */
        internal val RUNS = BackgroundWork.OneAtATime()

        /**
         * Runs the job about every six hours from now on, or stops it; with
         * Drive linked (as background.json says), only once there is a
         * network.
         */
        fun schedule(context: Context, on: Boolean) {
            val work = WorkManager.getInstance(context)
            if (!on) {
                work.cancelUniqueWork(NAME)
                return
            }
            val drive = try {
                !JSONObject(File(context.filesDir, AppFiles.BACKGROUND).readText()).isNull("drive")
            } catch (e: Exception) {
                // Unread: the network is asked for, as Drive may need it.
                true
            }
            val request = BackgroundWork.periodic(BackupWorker::class.java, 6, BackgroundWork.backupNetwork(drive))
            // UPDATE: Drive linked or unlinked since changes what it waits
            // for, keeping its place in time.
            work.enqueueUniquePeriodicWork(NAME, ExistingPeriodicWorkPolicy.UPDATE, request)
        }
    }
}
