package io.github.swz0103.expensetracker

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build
import androidx.core.content.IntentCompat
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Hands an APK that passed [UpdateGate] to Android as an install session,
 * which, unlike opening the file, is answered: Android asks the person,
 * and when the update is not installed [InstallReceiver] hears why. An
 * update installed is never heard of: it takes the running app's place.
 */
internal object InstallSession {
    /**
     * Writes [apk] into a session and commits it; throws when Android
     * gives none, for the caller to open the file instead.
     */
    fun begin(context: Context, apk: File) {
        val installer = context.packageManager.packageInstaller
        // One left behind by a try before this one would keep its copy.
        for (old in installer.mySessions) abandon(installer, old.sessionId)
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(context.packageName)
        params.setSize(apk.length())
        val id = installer.createSession(params)
        try {
            installer.openSession(id).use { session ->
                session.openWrite("app.apk", 0, apk.length()).use { out ->
                    apk.inputStream().use { it.copyTo(out, 1 shl 16) }
                    session.fsync(out)
                }
                InstallEnds.begun(id)
                session.commit(answers(context, id).intentSender)
            }
        } catch (e: Exception) {
            abandon(installer, id)
            throw e
        }
    }

    private fun abandon(installer: PackageInstaller, id: Int) {
        try {
            installer.abandonSession(id)
        } catch (e: Exception) {
            // Gone already.
        }
    }

    /** Where Android answers: this app's own receiver, never another's. */
    private fun answers(context: Context, id: Int): PendingIntent = PendingIntent.getBroadcast(
        context,
        id,
        Intent(context, InstallReceiver::class.java),
        // Android fills in the answer.
        PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0,
    )
}

/**
 * How an install ended, by Android's answer, in the names of `InstallEnd`
 * (app_update.dart). [verification] is why the developer was not
 * confirmed (`EXTRA_DEVELOPER_VERIFICATION_FAILURE_REASON`, Android 16.1
 * and later), null when that was not the reason; [message] is Android's
 * own sentence (`EXTRA_STATUS_MESSAGE`), which starts with the name of
 * what went wrong.
 */
internal fun installEnd(status: Int, verification: Int?, message: String? = null): String = when {
    verification == PackageInstaller.DEVELOPER_VERIFICATION_FAILED_REASON_DEVELOPER_BLOCKED -> "unverified"
    // Offline, or Google's check did not answer.
    verification != null -> "unchecked"
    // Android ends one the phone's own check refused (Play Protect) as
    // aborted, as it does one the person said no to: only the name tells
    // them apart.
    message?.startsWith(REFUSED_BY_A_CHECK) == true -> "blocked"
    status == PackageInstaller.STATUS_FAILURE_ABORTED -> "cancelled"
    status == PackageInstaller.STATUS_FAILURE_BLOCKED -> "blocked"
    status == PackageInstaller.STATUS_FAILURE_STORAGE -> "noSpace"
    else -> "failed"
}

/**
 * How Android names an install its package verifier refused or did not
 * answer for: `INSTALL_FAILED_VERIFICATION_FAILURE` and `_TIMEOUT`.
 */
private const val REFUSED_BY_A_CHECK = "INSTALL_FAILED_VERIFICATION_"

/**
 * The last session's end, kept until Dart asks for it, or Dart's question
 * kept until the end comes, whichever is first. On the main thread only,
 * but for [begun].
 */
internal object InstallEnds {
    @Volatile
    private var session = -1
    private var end: String? = null
    private var asking: MethodChannel.Result? = null

    /**
     * Whether the last session failed for no reason this app can name: some
     * phones' own installers take no session at all, so the next try opens
     * the file instead.
     */
    @Volatile
    var opensFile = false
        private set

    /** A session [id] is handed over: only its end counts from here on. */
    fun begun(id: Int) {
        session = id
    }

    /** Forgets the end of the session before, not asked for. */
    fun forget() {
        end = null
    }

    fun told(id: Int, how: String) {
        if (id != session) return
        opensFile = how == "failed"
        val waiting = asking
        asking = null
        if (waiting == null) end = how else waiting.success(how)
    }

    /** Answers [result] once the session ends; the question before, if still open, with nothing. */
    fun ask(result: MethodChannel.Result) {
        asking?.success(null)
        asking = null
        val told = end
        end = null
        if (told == null) asking = result else result.success(told)
    }
}

/** Android's answers about the session: first that the person must be asked, then how it ended. */
class InstallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1)
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            try {
                val ask = IntentCompat.getParcelableExtra(intent, Intent.EXTRA_INTENT, Intent::class.java)
                context.startActivity(ask!!.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            } catch (e: Exception) {
                InstallEnds.told(id, installEnd(PackageInstaller.STATUS_FAILURE, null))
            }
            return
        }
        val reason = PackageInstaller.EXTRA_DEVELOPER_VERIFICATION_FAILURE_REASON
        val verification = if (intent.hasExtra(reason)) intent.getIntExtra(reason, 0) else null
        val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
        InstallEnds.told(id, installEnd(status, verification, message))
    }
}
