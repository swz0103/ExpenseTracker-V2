package io.github.swz0103.expensetracker

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.TimeUnit

/**
 * Looks once a day, without the app being opened, for a newer version on
 * the release the APKs are published on, and says so in one notification
 * per new build; tapping it opens the app, where 關於 downloads it. Only
 * `update.json` is fetched; nothing of the ledger is read or sent.
 *
 * It follows 自動檢查新版本 in 關於, and 略過這一版 and 晚一點再說 as the app
 * itself does (background.json, which only the app writes), and does
 * nothing in a build made by hand, whose version code is 1
 * (lib/src/features/settings/model/app_update.dart).
 */
class UpdateWorker(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result {
        try {
            look()
        } catch (e: Exception) {
            // Tried again tomorrow.
        }
        return Result.success()
    }

    private fun look() {
        val context = applicationContext
        val asked = asked(File(context.filesDir, AppFiles.BACKGROUND))
        if (!asked.checks) return
        val current = currentBuild(context)
        if (current <= 1) return
        val info = UpdateFeed.fetch(URL(INFO_URL)) { it.openConnection() as HttpURLConnection }
        val newest = UpdateFeed.build(info) ?: return
        val kept = context.getSharedPreferences(NAME, Context.MODE_PRIVATE)
        if (!UpdateFeed.worthSaying(current, newest, kept.getInt(SAID, 0), asked, System.currentTimeMillis())) return
        // One that could not be shown was not said: it is once it can be.
        if (notify(context, UpdateFeed.version(info))) kept.edit().putInt(SAID, newest).apply()
    }

    /** What [settings] says of updates; the defaults without it, or for what it does not say. */
    private fun asked(settings: File): UpdateFeed.Asked {
        val handed = try {
            JSONObject(if (settings.exists()) settings.readText() else "{}")
        } catch (e: Exception) {
            // Unreadable: as when the app has not written it yet.
            JSONObject()
        }
        return UpdateFeed.Asked(
            checks = handed.optBoolean("updateChecks", true),
            skipped = handed.optInt("updateSkipped", 0),
            laterUntil = handed.optLong("updateLaterUntil", 0L),
        )
    }

    /** Says there is [version]; false when notifications, or this kind of them, are off. */
    private fun notify(context: Context, version: String?): Boolean {
        if (!Reminders.allowed(context)) return false
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(CHANNEL) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, NativeWords.UPDATE_CHANNEL, NotificationManager.IMPORTANCE_LOW).apply {
                    description = NativeWords.UPDATE_CHANNEL_ABOUT
                },
            )
        }
        if (Build.VERSION.SDK_INT >= 26 &&
            manager.getNotificationChannel(CHANNEL)?.importance == NotificationManager.IMPORTANCE_NONE
        ) {
            return false
        }
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            // The app is not running to word it: NativeWords holds its words.
            .setContentTitle(
                if (version == null) NativeWords.UPDATE_TITLE else NativeWords.UPDATE_TITLE_OF.format(version),
            )
            .setContentText(NativeWords.UPDATE_TEXT)
            .setContentIntent(MainActivity.opening(context, "", 900))
            .setAutoCancel(true)
            .build()
        manager.notify(NAME, 900, notification)
        return true
    }

    companion object {
        private const val NAME = "updates"
        private const val SAID = "said"
        private const val CHANNEL = "updates"
        private const val INFO_URL =
            "https://github.com/swz0103/ExpenseTracker-V2/releases/latest/download/update.json"

        /** Looks about once a day while there is a network. */
        fun schedule(context: Context) {
            val request = PeriodicWorkRequest.Builder(UpdateWorker::class.java, 1, TimeUnit.DAYS)
                .setConstraints(
                    Constraints.Builder()
                        .setRequiredNetworkType(NetworkType.CONNECTED)
                        .setRequiresBatteryNotLow(true)
                        .build(),
                )
                .build()
            WorkManager.getInstance(context)
                .enqueueUniquePeriodicWork(NAME, ExistingPeriodicWorkPolicy.KEEP, request)
        }

        private fun currentBuild(context: Context): Long {
            val info = context.packageManager.getPackageInfo(context.packageName, 0)
            @Suppress("DEPRECATION")
            return if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
        }
    }
}

/** What the job decides, kept apart from Android to be tested. */
internal object UpdateFeed {
    private val buildField = Regex("\"build\"\\s*:\\s*(\\d+)")
    private val versionField = Regex("\"version\"\\s*:\\s*\"(\\d+\\.\\d+\\.\\d+)\"")

    /** The build `update.json` names; null for anything else. Read
     *  without org.json, which unit tests do not have. */
    fun build(text: String): Int? =
        buildField.find(text)?.groupValues?.get(1)?.toIntOrNull()

    /** The version `update.json` names, as the app shows it (0.20.0);
     *  null when it names none. */
    fun version(text: String): String? = versionField.find(text)?.groupValues?.get(1)

    /** The most of `update.json` read, as the app reads it (`maxUpdateInfoBytes`). */
    const val MAX_INFO = 64 * 1024

    /** The most redirects followed, as the app follows (`BoundedHttps.maxRedirects`). */
    const val MAX_REDIRECTS = 5

    /**
     * Where GitHub may send `update.json` on: its own hosts over `https`,
     * as the app allows (`AndroidUpdatePort._github`).
     */
    fun mayFollow(to: URL): Boolean {
        val host = to.host.lowercase()
        return to.protocol == "https" &&
            (host == "github.com" || host.endsWith(".github.com") || host.endsWith(".githubusercontent.com"))
    }

    /**
     * `update.json` at [url], opened with [open]: a redirect is
     * followed only where [mayFollow] allows, at most [MAX_REDIRECTS], and
     * at most [MAX_INFO] bytes are read; anything else throws, and the job
     * looks again tomorrow.
     */
    fun fetch(url: URL, open: (URL) -> HttpURLConnection): String {
        var at = url
        repeat(MAX_REDIRECTS + 1) {
            val connection = open(at)
            try {
                connection.connectTimeout = 15_000
                connection.readTimeout = 15_000
                connection.instanceFollowRedirects = false
                val status = connection.responseCode
                if (status in REDIRECTS) {
                    val to = URL(at, connection.getHeaderField("Location") ?: throw IOException("A redirect to nowhere."))
                    if (!mayFollow(to)) throw IOException("A redirect was refused.")
                    at = to
                    return@repeat
                }
                if (status != 200) throw IOException("HTTP $status")
                return connection.inputStream.use { CappedCopy.answer(it, MAX_INFO) }.toString(Charsets.UTF_8)
            } finally {
                connection.disconnect()
            }
        }
        throw IOException("Too many redirects.")
    }

    private val REDIRECTS = setOf(301, 302, 303, 307, 308)

    /**
     * What the person asked for of updates: whether to look at all, the
     * build 略過這一版 passed over (0 for none) and until when, in
     * milliseconds since 1970, 晚一點再說 put them off (0 when not).
     */
    data class Asked(val checks: Boolean = true, val skipped: Int = 0, val laterUntil: Long = 0L)

    /**
     * Said once per newer build: not again for one already [said], nor for
     * one passed over, nor at [now] while put off (`AppUpdate.mayOffer`).
     */
    fun worthSaying(current: Long, newest: Int, said: Int, asked: Asked, now: Long): Boolean =
        newest > current && newest != said && newest != asked.skipped && now >= asked.laterUntil
}
