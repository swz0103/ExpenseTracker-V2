package io.github.swz0103.expensetracker

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the app and answers `expense_tracker/platform`
 * (lib/src/app/android/), one [ChannelHandler] per concern: the Keystore
 * key for fingerprint unlock, receipt photos, files and the save and open
 * dialogs, the calendar, notifications and Google Drive. This class keeps
 * only what belongs to the activity itself: keeping the screen out of the
 * recent apps list, and out of screenshots until the app says otherwise
 * ([LockHandler]), and the shortcuts, widget and notifications that open
 * the composer. Those only hand the app what was asked for (`quick`): the
 * app's lock gate decides when the composer may open.
 */
class MainActivity : FlutterFragmentActivity() {
    /** What keeps the window out of screenshots: the app's word, and being away. */
    private val guard = WindowGuard()

    // Made with the activity: each registers its activity results now.
    private val handlers: List<ChannelHandler> = listOf(
        KeystoreHandler(this),
        LockHandler(this, guard),
        PhotosHandler(this),
        FilesHandler(this),
        CalendarHandler(this),
        RemindersHandler(this),
        GoogleHandler(this),
        NetworkHandler(this),
        FolderHandler(this),
        BackupsHandler(this),
        WidgetsHandler(this),
        // The installer for a downloaded update: the sideload build only.
        *SelfUpdate.handlers(this).toTypedArray(),
        ScanHandler(this),
        HapticsHandler(this),
        ClipboardHandler(this),
        NoticesHandler(this),
    )
    private var channel: MethodChannel? = null

    /** What a shortcut, the widget or a notification asked for, until taken. */
    private var pendingQuick: String? = null

    /**
     * Whether Dart has taken the action the app opened with
     * (`takeQuickAction`); its handler is listening from then on, so later
     * actions are sent to it rather than kept.
     */
    private var dartTakes = false

    /** Whether this activity is being restored rather than opened afresh. */
    private var restored = false

    /**
     * Takes the shortcut or widget action out of [intent], so it runs once.
     * An intent reopened from the recent-apps list still carries the extra
     * of its first launch, which was already acted on: it is ignored.
     */
    private fun quickOf(intent: Intent?): String? {
        val quick = intent?.getStringExtra(EXTRA_QUICK) ?: return null
        intent.removeExtra(EXTRA_QUICK)
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return null
        return quick
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Set before the engine is configured (during super.onCreate).
        restored = savedInstanceState != null
        super.onCreate(savedInstanceState)
        // Out of screenshots and recordings from the first frame: the app
        // opens on its lock screen, and says so itself once it runs
        // (`secureScreen`, LockHandler), lifting it over an open ledger
        // unless 禁止截圖 is on.
        LockWindow.secure(window, guard.secure)
        // Sideload build: looks for a newer version once a day while
        // 自動檢查新版本 is on. Play build: nothing.
        SelfUpdate.start(applicationContext)
        // Android 13 and later show no picture of the app in the recent
        // apps list, so the app needs no cover of its own (privacy_cover.dart)
        // and a screenshot or the notification shade leaves it as it is.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }
    }

    /**
     * Below Android 13 the recent apps list takes its picture of the app as
     * it leaves: the window is secured first, so the picture is blank even
     * when 禁止截圖 is off and the app's own cover is not drawn yet.
     */
    override fun onPause() {
        LockWindow.secure(window, guard.leaving())
        super.onPause()
    }

    /**
     * The person pressed home or recents: told before [onPause], so the
     * window is secured a step earlier, ahead of the transition in which
     * some phones take that picture. Not on losing
     * focus: a dialog or the notification shade over the app is not
     * leaving it, and would flip the flag back and forth.
     */
    override fun onUserLeaveHint() {
        LockWindow.secure(window, guard.leaving())
        super.onUserLeaveHint()
    }

    /** Back on the screen: screenshots are as the app asked again. */
    override fun onResume() {
        super.onResume()
        LockWindow.secure(window, guard.back())
        // Sideload build: opened after an update, by itself or not.
        SelfUpdate.shown(applicationContext)
    }

    /**
     * Each action reaches Dart exactly once. Until Dart has called
     * `takeQuickAction` (its handler is set just before), the newest action
     * is kept for that call; afterwards each one is sent as `quickAction`
     * and not kept.
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val quick = quickOf(intent) ?: return
        val methods = channel
        if (dartTakes && methods != null) {
            methods.invokeMethod("quickAction", quick)
        } else {
            pendingQuick = quick
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // A new engine runs Dart afresh, which takes the action once more.
        dartTakes = false
        // A restored activity's intent is the one already acted on.
        val opening = quickOf(intent)
        if (!restored) opening?.let { pendingQuick = it }
        val methods = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = methods
        methods.setMethodCallHandler { call, result ->
            when (call.method) {
                "takeQuickAction" -> {
                    result.success(pendingQuick)
                    pendingQuick = null
                    dartTakes = true
                }
                "hidesRecents" ->
                    result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
                else -> if (handlers.none { it.handle(call, result) }) result.notImplemented()
            }
        }
    }

    companion object {
        /**
         * The intent extra of a shortcut (res/xml/shortcuts.xml), the widget
         * or a notification.
         */
        const val EXTRA_QUICK = "quick"

        /**
         * Opens the app, on what [quick] names (`expense` or `income`, the
         * composer; `budgets`, 預算管理; `figures`, 桌面小工具's choice of
         * figures); [code] keeps each one's PendingIntent apart.
         */
        fun opening(context: Context, quick: String, code: Int, data: String? = null): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            if (quick.isNotEmpty()) intent.putExtra(EXTRA_QUICK, quick)
            // Only tells this PendingIntent from another under the same
            // [code] ([ReminderAlarms.alertUri]); the app takes no links
            // (flutter_deeplinking_enabled is off in the manifest).
            if (data != null) intent.data = Uri.parse(data)
            return PendingIntent.getActivity(
                context,
                code,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
        private const val CHANNEL = "expense_tracker/platform"
    }
}
