package io.github.swz0103.expensetracker

import android.content.Context
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.ClearTokenRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.Scope
import com.google.android.gms.tasks.Tasks
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.concurrent.TimeUnit

/**
 * Uploads a backup to the folder 記帳本備份 on Google Drive from the
 * background job (BackupWorker.kt), as DriveBackup.upload does in the app
 * (drive_backup.dart): the same folder, the same mark of the ledger, the
 * newest the app keeps of that ledger kept and older ones moved to the
 * Drive trash, all as the app hands them over ([BackupPlan.Handed]).
 * It never shows Google's screens: without access already given, it does
 * nothing.
 */
internal class DriveUploader(
    private val context: Context,
    /** The app's rules: the folder's name, how many stay, the names' end. */
    private val plan: BackupPlan.Handed,
    /** Whether WorkManager stopped the run: checked before each part of an upload. */
    private val stopped: () -> Boolean = { false },
) {
    class Refused(val status: Int, message: String) : IOException(message)

    private var token: String? = null

    /** An access token already granted for `drive.file`; null when Google would ask. */
    private fun access(): String? {
        token?.let { return it }
        val request = AuthorizationRequest.builder()
            .setRequestedScopes(listOf(Scope(DRIVE_SCOPE)))
            .build()
        val granted = Tasks.await(
            Identity.getAuthorizationClient(context).authorize(request),
            60,
            TimeUnit.SECONDS,
        )
        if (granted.hasResolution()) return null
        token = granted.accessToken
        return token
    }

    private class Response(val status: Int, val location: String?, val range: String?, val body: String)

    /**
     * Sends a request with the access token; once more with a fresh token
     * when Google says the old one ran out.
     */
    private fun send(
        method: String,
        url: String,
        headers: Map<String, String> = emptyMap(),
        text: String? = null,
        parcel: BackupParcel? = null,
        from: Long = 0,
        length: Long = 0,
        also: Set<Int> = emptySet(),
    ): Response {
        for (attempt in 0..1) {
            val bearer = access() ?: throw NotAllowed()
            val connection = URL(url).openConnection() as HttpURLConnection
            try {
                connection.connectTimeout = CONNECT_WAIT_MS
                connection.readTimeout = ANSWER_WAIT_MS
                // A redirect would carry the token and the backup on to
                // wherever it points: none is followed.
                connection.instanceFollowRedirects = false
                // HttpURLConnection has no PATCH; Google takes the override.
                if (method == "PATCH") {
                    connection.requestMethod = "POST"
                    connection.setRequestProperty("X-HTTP-Method-Override", "PATCH")
                } else {
                    connection.requestMethod = method
                }
                connection.setRequestProperty("Authorization", "Bearer $bearer")
                headers.forEach { (name, value) -> connection.setRequestProperty(name, value) }
                when {
                    parcel != null -> {
                        connection.doOutput = true
                        connection.setFixedLengthStreamingMode(length)
                        connection.outputStream.use { out ->
                            parcel.open(from).use { ResumableUpload.copy(it, out, length) }
                        }
                    }
                    method == "PUT" -> {
                        // A status query of an upload: no body.
                        connection.doOutput = true
                        connection.setFixedLengthStreamingMode(0)
                        connection.outputStream.close()
                    }
                    text != null -> {
                        val bytes = text.toByteArray(Charsets.UTF_8)
                        connection.doOutput = true
                        connection.setFixedLengthStreamingMode(bytes.size)
                        connection.outputStream.use { it.write(bytes) }
                    }
                }
                val status = connection.responseCode
                val stream = if (status in 200..299) connection.inputStream else connection.errorStream
                val body = stream?.use { body(it) } ?: ""
                if (status == 401 && attempt == 0) {
                    token = null
                    Tasks.await(
                        Identity.getAuthorizationClient(context)
                            .clearToken(ClearTokenRequest.builder().setToken(bearer).build()),
                        30,
                        TimeUnit.SECONDS,
                    )
                    continue
                }
                // Drive's own sentence can name the account or a file: the
                // status alone goes on.
                if (status !in 200..299 && status !in also) throw Refused(status, "HTTP $status")
                return Response(
                    status,
                    connection.getHeaderField("Location"),
                    connection.getHeaderField("Range"),
                    body,
                )
            } finally {
                connection.disconnect()
            }
        }
        throw NotAllowed()
    }

    class NotAllowed : IOException("Google Drive access was not given.")

    private fun encode(text: String) = URLEncoder.encode(text, "UTF-8")

    private fun quote(text: String) = text.replace("\\", "\\\\").replace("'", "\\'")

    /** The folder's id, made when there is none. */
    private fun folder(): String {
        val query = "name='${quote(plan.driveFolder)}' and mimeType='$FOLDER_TYPE' and trashed=false"
        val found = send("GET", "$API?q=${encode(query)}&fields=${encode("files(id)")}&spaces=drive")
        val files = JSONObject(found.body).optJSONArray("files") ?: JSONArray()
        if (files.length() > 0) return files.getJSONObject(0).getString("id")
        val made = send(
            "POST",
            "$API?fields=id",
            mapOf("Content-Type" to "application/json; charset=utf-8"),
            JSONObject().put("name", plan.driveFolder).put("mimeType", FOLDER_TYPE).toString(),
        )
        return JSONObject(made.body).getString("id")
    }

    /**
     * What a backup goes up marked with, as the app marks its own: its
     * [ledger], the book's history ([lineage]) and [revision] it holds,
     * and the key [epoch] it is sealed with. What is not known is left
     * out.
     */
    class Marks(val ledger: String, val lineage: String?, val revision: Int, val epoch: Int?) {
        fun properties(): Map<String, String> = buildMap {
            put("ledger", ledger)
            put(REVISION, revision.toString())
            lineage?.let { put(LINEAGE, it) }
            epoch?.let { put(EPOCH, it.toString()) }
        }
    }

    /**
     * Uploads [parcel] into the folder with its [marks], then moves that ledger's
     * backups beyond those the plan keeps ([BackupPlan.beyond]) to the
     * Drive trash, once Drive holds what was sent ([ended]); pruning is
     * best effort. An upload cut short is kept
     * in [sessions] and goes on from where Drive says it stopped the next
     * time the same file is uploaded, rather than from the start.
     */
    fun upload(parcel: BackupParcel, marks: Marks, sessions: UploadSession.Store) {
        val parent = folder()
        val size = parcel.size
        var location: String? = null
        var from = 0L
        val saved = sessions.read()?.takeIf { it.fits(parcel) && isGoogleUpload(it.location) }
        if (saved != null) {
            // Asks how much Drive has: 308 with the bytes it holds, or 2xx
            // when it has it all; an upload it no longer knows starts anew.
            val asked = try {
                send(
                    "PUT",
                    saved.location,
                    mapOf("Content-Range" to ResumableUpload.query(size)),
                    also = setOf(ResumableUpload.INCOMPLETE),
                )
            } catch (e: Refused) {
                if (e.status != 404 && e.status != 410) throw e
                null
            }
            when (asked?.status) {
                null -> sessions.clear()
                ResumableUpload.INCOMPLETE -> {
                    location = saved.location
                    from = ResumableUpload.nextByte(asked.range)
                }
                else -> return ended(asked.body, parcel, parent, marks.ledger, sessions)
            }
        }
        if (stopped()) throw BackgroundWork.Stopped()
        val target = location ?: start(parcel, marks, parent).also {
            sessions.write(UploadSession(it, parcel.name, size))
        }
        var said = ""
        // In parts, each a request of its own, so a run WorkManager stops
        // ends between two; the next goes on from what Drive holds.
        ResumableUpload.inParts(from, size, stopped) { first, last ->
            val answer = send(
                "PUT",
                target,
                mapOf(
                    "Content-Type" to "application/octet-stream",
                    "Content-Range" to ResumableUpload.part(first, last, size),
                ),
                parcel = parcel,
                from = first,
                length = last - first + 1,
                also = setOf(ResumableUpload.INCOMPLETE),
            )
            said = answer.body
            if (answer.status == ResumableUpload.INCOMPLETE) ResumableUpload.nextByte(answer.range) else null
        }
        ended(said, parcel, parent, marks.ledger, sessions)
    }

    /**
     * Ends the upload of [parcel] Drive has whole, as it says in [answer]
     * ([HELD_FIELDS]): a copy other than what was sent is moved to the
     * trash and the upload refused ([BackupPlan.CopyUnread]), as the app
     * does (`DriveBackup.upload`); and nothing older goes while Drive does
     * not say enough to tell.
     */
    private fun ended(
        answer: String,
        parcel: BackupParcel,
        parent: String,
        ledger: String,
        sessions: UploadSession.Store,
    ) {
        val said = try {
            JSONObject(answer)
        } catch (e: JSONException) {
            JSONObject()
        }
        val id = said.optString("id")
        val held = ResumableUpload.held(
            said.optString("size").toLongOrNull(),
            said.optString("sha256Checksum").ifEmpty { null },
            parcel.size,
        ) { Sha256.hex(parcel.open().use { Sha256.of(it, stopped) }) }
        if (held == false) {
            sessions.clear()
            try {
                if (id.isNotEmpty()) trash(id)
            } catch (e: IOException) {
                // Said failed all the same.
            }
            throw BackupPlan.CopyUnread()
        }
        ResumableUpload.finish(sessions) { if (held == true) prune(parent, ledger, id) }
    }

    /** Asks Drive for an upload address of [parcel] into [parent]. */
    private fun start(parcel: BackupParcel, marks: Marks, parent: String): String {
        val start = send(
            "POST",
            "$UPLOAD?uploadType=resumable&fields=${encode(HELD_FIELDS)}",
            mapOf(
                "Content-Type" to "application/json; charset=utf-8",
                "X-Upload-Content-Type" to "application/octet-stream",
                "X-Upload-Content-Length" to parcel.size.toString(),
            ),
            JSONObject()
                .put("name", parcel.name)
                .put("parents", JSONArray().put(parent))
                .put("mimeType", "application/octet-stream")
                .put("appProperties", JSONObject(marks.properties()))
                .toString(),
        )
        val location = start.location ?: throw Refused(0, "no upload address")
        // The backup and the token go only to Google's own upload host.
        if (!isGoogleUpload(location)) throw Refused(0, "upload address")
        return location
    }

    /**
     * Moves [ledger]'s backups in [parent] beyond those kept to the trash,
     * never the one just [sent]; none when Drive's list is not all of
     * them, or does not have that one.
     */
    private fun prune(parent: String, ledger: String, sent: String) {
        val query = "'${quote(parent)}' in parents and trashed=false and " +
            "appProperties has { key='ledger' and value='${quote(ledger)}' }"
        // Every page, as the app reads them.
        var complete = true
        val (all, ended) = BackupPlan.allPages(MOST_PAGES) { token ->
            val listed = send(
                "GET",
                "$API?q=${encode(query)}&fields=${encode("nextPageToken,incompleteSearch,files(id,name,modifiedTime,appProperties)")}" +
                    "&orderBy=${encode("modifiedTime desc")}&pageSize=100&spaces=drive" +
                    (token?.let { "&pageToken=${encode(it)}" } ?: ""),
            )
            val answer = JSONObject(listed.body)
            if (answer.optBoolean("incompleteSearch")) complete = false
            val files = answer.optJSONArray("files") ?: JSONArray()
            (0 until files.length()).map { files.getJSONObject(it) } to
                answer.optString("nextPageToken")
        }
        if (!ended || !complete || all.none { it.optString("id") == sent }) return
        // Those sent before backups were marked with their revision are
        // older than any that is, the last to come to Drive first: below 0,
        // where no revision is.
        val ours = all
            .filter { it.optString("name").endsWith(plan.suffix) }
            .map { it to (BackupPlan.driveTime(it.optString("modifiedTime")) ?: 0L) }
            .sortedByDescending { (_, at) -> at }
            .mapIndexed { i, (file, at) ->
                val marks = file.optJSONObject("appProperties")
                BackupPlan.Kept(
                    file,
                    marks?.optString(REVISION)?.toIntOrNull() ?: (-1 - i),
                    at,
                    marks?.optString(LINEAGE)?.ifEmpty { null },
                )
            }
        for (old in BackupPlan.beyond(ours, plan) { it.optString("id") == sent }) trash(old.getString("id"))
    }

    /** Moves the file [id] to the Drive trash; one already gone is fine. */
    private fun trash(id: String) {
        try {
            send(
                "PATCH",
                "$API/${encode(id)}?fields=id",
                mapOf("Content-Type" to "application/json; charset=utf-8"),
                "{\"trashed\":true}",
            )
        } catch (e: Refused) {
            if (e.status != 404) throw e
        }
    }

    internal companion object {
        /** The most pages of a ledger's backups read before pruning, as the app reads (`DriveBackup._mostPages`). */
        private const val MOST_PAGES = 50

        /** What Drive is asked to say of a backup once it has it whole (`DriveBackup.heldFields`). */
        private const val HELD_FIELDS = "id,size,sha256Checksum"

        /** The property a backup's lineage is marked with (`DriveBackup.lineageProperty`). */
        private const val LINEAGE = "lineage"

        /** The property the ledger's revision it holds is marked with (`DriveBackup.revisionProperty`). */
        private const val REVISION = "revision"

        /** The property the key epoch it is sealed with is marked with (`DriveBackup.epochProperty`). */
        private const val EPOCH = "epoch"

        /**
         * The most of an answer read: Drive's answers here are a folder's
         * id, a page of backups' names or an error's few lines.
         */
        const val MAX_ANSWER = 1024 * 1024

        /**
         * How long a connection to Drive may take to open, in ms: the
         * app's own (`BoundedHttps.connectionWait`, 20 s).
         */
        const val CONNECT_WAIT_MS = 20_000

        /**
         * How long Drive's answer is waited for, in ms: an upload sends a
         * part of the backup first; the app's own (`IoDriveHttp.answerWait`,
         * 5 minutes). Both held to the app's by kotlin_mirrors_test.
         */
        const val ANSWER_WAIT_MS = 300_000

        /** Drive's answer [input] as text, at most [MAX_ANSWER] bytes. */
        fun body(input: java.io.InputStream): String =
            CappedCopy.answer(input, MAX_ANSWER).toString(Charsets.UTF_8)

        /** Whether [location] is Google's own upload address, over HTTPS. */
        fun isGoogleUpload(location: String): Boolean {
            val uri = try {
                java.net.URI(location)
            } catch (e: Exception) {
                return false
            }
            val host = uri.host?.lowercase() ?: return false
            return uri.scheme == "https" &&
                (host == "googleapis.com" || host.endsWith(".googleapis.com"))
        }

        private const val DRIVE_SCOPE = "https://www.googleapis.com/auth/drive.file"
        private const val FOLDER_TYPE = "application/vnd.google-apps.folder"
        private const val API = "https://www.googleapis.com/drive/v3/files"
        private const val UPLOAD = "https://www.googleapis.com/upload/drive/v3/files"
    }
}
