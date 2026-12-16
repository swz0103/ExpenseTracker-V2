package io.github.swz0103.expensetracker

import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import android.view.Window
import android.view.WindowManager
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The phone's part of the app's lock gate (lib/src/core/platform/lock_gate.dart,
 * lib/src/app/android/lock_adapter.dart): keeping the window out of
 * screenshots, putting the app behind the others without closing it, and a
 * clock no setting moves for the wait after wrong passwords. The app decides
 * all of it; this only does what it is told.
 */
internal class LockHandler(
    private val activity: FragmentActivity,
    /** The window's guard, which the activity also tells when it is away. */
    private val guard: WindowGuard,
) : ChannelHandler {
    override fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "secureScreen" -> {
                guard.asked = call.argument<Boolean>("on")
                LockWindow.secure(activity.window, guard.secure)
                result.success(null)
            }
            // Back on the first screen: the app stays open behind the others,
            // as after the home button, so its ledger is not closed.
            "moveToBack" -> {
                activity.moveTaskToBack(true)
                result.success(null)
            }
            "uptime" -> result.success(
                LockWindow.uptime(
                    Settings.Global.getInt(activity.contentResolver, Settings.Global.BOOT_COUNT, -1),
                    SystemClock.elapsedRealtime(),
                ),
            )
            else -> return false
        }
        return true
    }
}

/**
 * What the window's `FLAG_SECURE` follows: what the app last asked
 * ([asked], `secureScreen`), and whether the activity is away ([away],
 * between its onPause and onResume).
 */
internal class WindowGuard(private val sdk: Int = Build.VERSION.SDK_INT) {
    var asked: Boolean? = null
    var away = false

    /** Whether the window is kept out of screenshots now. */
    val secure: Boolean get() = LockWindow.secure(asked, away, sdk)

    /**
     * The activity is leaving: told as early as Android says so (the
     * person pressed home or recents, `onUserLeaveHint`), and again at
     * `onPause`. Whether the window is then kept out of screenshots.
     */
    fun leaving(): Boolean {
        away = true
        return secure
    }

    /** The activity is back on the screen (`onResume`). */
    fun back(): Boolean {
        away = false
        return secure
    }
}

/** What [LockHandler] works out, kept apart from Android to be tested. */
internal object LockWindow {
    /**
     * Whether the window is kept out of screenshots, recordings and the
     * recent apps list for what the app asked: always, unless it plainly
     * says not to. So is it from the moment the activity is made
     * ([MainActivity.onCreate]), before the app has said anything: the first
     * thing shown is the lock screen.
     */
    fun wanted(asked: Boolean?): Boolean = asked != false

    /**
     * Whether the window is kept out of screenshots for what the app
     * [asked], while the activity is [away] or not, on Android [sdk]
     * (SEC-07). Below Android 13 the recent apps list keeps a picture of
     * the app taken as it leaves, often before the app's own cover
     * (privacy_cover.dart) is drawn: so the window is secured while away,
     * and on coming back is as the app asked. From 13 on the activity
     * gives no picture to that list at all (MainActivity.onCreate).
     */
    fun secure(asked: Boolean?, away: Boolean, sdk: Int): Boolean =
        wanted(asked) || (away && sdk < Build.VERSION_CODES.TIRAMISU)

    /** Sets or clears `FLAG_SECURE` on [window]. */
    fun secure(window: Window, on: Boolean) {
        if (on) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    /**
     * How long the phone has run since it started, sleep included
     * ([elapsedMs]), with a name for that start made of its count of starts
     * ([bootCount]); no name when the phone does not tell the count (below
     * zero), and the app then goes by the wall clock.
     */
    fun uptime(bootCount: Int, elapsedMs: Long): Map<String, Any?> = mapOf(
        "boot" to if (bootCount < 0) null else "boot-$bootCount",
        "upMs" to elapsedMs,
    )
}
