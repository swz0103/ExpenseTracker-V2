package io.github.swz0103.expensetracker

import android.app.Activity
import android.app.KeyguardManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** What is done once the app was updated ([afterUpdate]). */
internal enum class AfterUpdate {
    /** Nothing: it did not update itself, is open already, or may not say so. */
    NOTHING,

    /** The app is opened. */
    OPEN,

    /** One notification says it is done; a tap on it opens the app. */
    TELL,
}

/**
 * Whether the app opens itself after an update. Any app may up to Android
 * 9, and this one does unless 更新後自動打開 was turned off ([wanted], null
 * while it was never touched). From Android 10 only an app allowed to show
 * over others may ([overlays]), and only one it was turned on in does.
 */
internal fun mayOpenItself(sdk: Int, wanted: Boolean?, overlays: Boolean): Boolean =
    if (sdk <= 28) wanted != false else wanted == true && overlays

/**
 * What an update is followed by. Only one of the app's own ([itself]) is
 * followed by anything: whoever installs it in another way opens it there.
 * Once it has been [opened] there is nothing left to do. It is opened where
 * it [mayOpen], and not over a lock screen or a call (the phone is not
 * [free]); else it says it is done where it [mayTell].
 */
internal fun afterUpdate(
    itself: Boolean,
    opened: Boolean,
    mayOpen: Boolean,
    free: Boolean,
    mayTell: Boolean,
): AfterUpdate = when {
    !itself || opened -> AfterUpdate.NOTHING
    mayOpen && free -> AfterUpdate.OPEN
    mayTell -> AfterUpdate.TELL
    else -> AfterUpdate.NOTHING
}

/**
 * Brings the app back after an update, which ends the running one: Android
 * does not open it again by itself. Nothing of the ledger is read or shown.
 */
internal object Reopening {
    /**
     * How long the app may take to be on the screen once started. Well
     * under the ten seconds a broadcast is given at the least; one that
     * comes later still takes the notification away ([shown]).
     */
    private const val OPENS_WITHIN_SECONDS = 6L

    private const val TAG = "updated"
    private const val ID = 901

    /** Done once the app was on the screen in this process, which the update began anew. */
    private val onScreen = CountDownLatch(1)
    private val opened get() = onScreen.count == 0L

    /** The app is on the screen: the notification has nothing left to say. */
    fun shown(context: Context) {
        if (opened) return
        onScreen.countDown()
        manager(context).cancel(TAG, ID)
    }

    /**
     * The app was just replaced by a newer version (`RestartReceiver`, off
     * the main thread). Some phones stop a start from the background
     * without a word, whatever Android allows: so one that is not on the
     * screen soon after is told of instead.
     */
    fun updated(context: Context) {
        if (next(context, mayOpen(context, wanted(context))) == AfterUpdate.OPEN && start(context)) {
            onScreen.await(OPENS_WITHIN_SECONDS, TimeUnit.SECONDS)
        }
        if (next(context, mayOpen = false) == AfterUpdate.TELL) tell(context)
    }

    private fun next(context: Context, mayOpen: Boolean): AfterUpdate =
        afterUpdate(installedItself(context), opened, mayOpen, free(context), mayTell(context))

    /**
     * What the person is told comes next while an update installs, by its
     * name in `AfterInstall` (update_status.dart), with 更新後自動打開 as the
     * app has it ([wanted]): the newer version goes by the same rule.
     */
    fun expected(context: Context, wanted: Boolean?): String =
        when (afterUpdate(true, false, mayOpen(context, wanted), true, mayTell(context))) {
            AfterUpdate.OPEN -> "opens"
            AfterUpdate.TELL -> "tells"
            AfterUpdate.NOTHING -> "closes"
        }

    private fun mayOpen(context: Context, wanted: Boolean?) =
        mayOpenItself(Build.VERSION.SDK_INT, wanted, Settings.canDrawOverlays(context))

    /** 更新後自動打開 as the app handed it over; null when never touched, or not to be read. */
    private fun wanted(context: Context): Boolean? = try {
        val handed = JSONObject(File(context.filesDir, AppFiles.BACKGROUND).readText())
        if (handed.isNull("updateOpens")) null else handed.getBoolean("updateOpens")
    } catch (e: Exception) {
        // As when the app has not handed anything over yet.
        null
    }

    /**
     * How this phone stands on an app opening itself, by its name in
     * `OverlayAccess` (update_status.dart).
     */
    fun access(context: Context): String = when {
        Build.VERSION.SDK_INT <= 28 -> "notNeeded"
        Settings.canDrawOverlays(context) -> "allowed"
        else -> "missing"
    }

    /**
     * Opens the system's page for it, the app's own on Android 10 and the
     * list of all apps after; false where a phone has none.
     */
    fun askAccess(activity: Activity): Boolean = try {
        activity.startActivity(
            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:${activity.packageName}")),
        )
        true
    } catch (e: Exception) {
        // The app says so.
        false
    }

    private fun mayTell(context: Context) = Reminders.allowed(context) && !channelOff(context, TAG)

    /**
     * Whether the last install of this app was one it asked for itself:
     * Android notes anew with each who did, the person's file manager,
     * a computer (adb) or the app.
     */
    @Suppress("DEPRECATION")
    fun installedItself(context: Context): Boolean {
        val packages = context.packageManager
        val by = if (Build.VERSION.SDK_INT >= 30) {
            packages.getInstallSourceInfo(context.packageName).initiatingPackageName
        } else {
            packages.getInstallerPackageName(context.packageName)
        }
        return by == context.packageName
    }

    /** Whether nothing is in the way: the phone on and unlocked, and no call, in any app. */
    private fun free(context: Context): Boolean {
        val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        val lock = context.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        return power.isInteractive && !lock.isKeyguardLocked && audio.mode == AudioManager.MODE_NORMAL
    }

    /** Opens the app as its icon does; false when it cannot even be tried. */
    private fun start(context: Context): Boolean = try {
        context.startActivity(context.packageManager.getLaunchIntentForPackage(context.packageName)!!)
        true
    } catch (e: Exception) {
        // The notification says it instead.
        false
    }

    private fun tell(context: Context) {
        val manager = manager(context)
        if (Build.VERSION.SDK_INT >= 26) {
            // Shown over what is on the screen, without a sound: the person
            // pressed 安裝 a moment ago.
            manager.createNotificationChannel(
                NotificationChannel(TAG, NativeWords.UPDATED_CHANNEL, NotificationManager.IMPORTANCE_HIGH).apply {
                    description = NativeWords.UPDATED_CHANNEL_ABOUT
                    setSound(null, null)
                },
            )
        }
        val version = context.packageManager.getPackageInfo(context.packageName, 0).versionName
        val notification = NotificationCompat.Builder(context, TAG)
            .setSmallIcon(R.drawable.ic_notification)
            // The app is not running to word it: NativeWords holds its words.
            .setContentTitle(
                if (version == null) NativeWords.UPDATED_TITLE else NativeWords.UPDATED_TITLE_OF.format(version),
            )
            .setContentText(NativeWords.UPDATED_TEXT)
            .setContentIntent(MainActivity.opening(context, "", ID))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .build()
        manager.notify(TAG, ID, notification)
        // Opened in the meantime: [shown] may have come before it was there.
        if (opened) manager.cancel(TAG, ID)
    }

    private fun manager(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    /** Whether the person turned the notifications of [channel] off; not one that was never made. */
    fun channelOff(context: Context, channel: String): Boolean =
        Build.VERSION.SDK_INT >= 26 &&
            manager(context).getNotificationChannel(channel)?.importance == NotificationManager.IMPORTANCE_NONE
}
