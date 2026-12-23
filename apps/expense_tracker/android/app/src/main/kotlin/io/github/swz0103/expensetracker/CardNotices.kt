package io.github.swz0103.expensetracker

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import androidx.core.app.NotificationManagerCompat
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Hands the card notices of a person's bank to the ledger (自動帶入), once
 * they have allowed it in the phone's own settings. Of the apps in [APPS]
 * only a notice with that bank's own mark is kept, sealed into the
 * ledger's inbox ([InboxWriter]) for the app to read when it is next
 * opened (lib/src/app/inbox_notices.dart); every other notice, of any
 * app, is let go unread: a balance or a code to sign in with is never
 * kept.
 */
class CardNotices : NotificationListenerService() {
    /** Those shown while the phone was not listening, such as after a
     *  restart; one kept before lands on its own file again. */
    override fun onListenerConnected() {
        val shown = try {
            activeNotifications
        } catch (e: RuntimeException) {
            // The phone let go of the listener meanwhile.
            null
        }
        shown?.forEach(::keep)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) = keep(sbn)

    private fun keep(sbn: StatusBarNotification) {
        val app = sbn.packageName
        if (app !in APPS) return
        val extras = sbn.notification?.extras ?: return
        val text = cardText(
            app,
            title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString(),
            short = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString(),
            long = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString(),
        ) ?: return
        val context = applicationContext
        val id = idOf(sbn.key, text)
        val at = sbn.postTime
        ReceiverWork.run({}, ReceiverWork.POOL, {
            val item = JSONObject()
                .put("kind", "notice")
                .put("id", id)
                .put("from", app)
                .put("at", minuteOf(at))
                .put("text", text)
            InboxWriter.post(context, item.toString().toByteArray(Charsets.UTF_8), "notice-$id.json")
        }) {
            Log.w(TAG, "a notice was not kept: ${it.javaClass.simpleName}")
        }
    }

    companion object {
        private const val TAG = "CardNotices"

        /** The most of a notice kept, in characters. */
        const val MOST_TEXT = 500

        /**
         * The banks' apps read, each with the mark its card notices carry:
         * `NoticeReader` in the captures module, which a test there holds
         * this to (test/app/android/notice_adapter_test.dart).
         */
        val APPS = mapOf(
            "com.cathaybk.mymobibank.android" to NativeWords.CATHAY_CARD_NOTICE,
        )

        /** What [app]'s notice tells of a purchase, from the bank's mark
         *  on; null for any other notice. */
        fun cardText(app: String, title: String?, short: String?, long: String?): String? {
            val mark = APPS[app] ?: return null
            val told = listOfNotNull(long, short).firstOrNull { mark in it }
                ?: title?.takeIf { mark in it }?.plus(long ?: short ?: "")
                ?: return null
            return told.substring(told.indexOf(mark)).trim().take(MOST_TEXT)
        }

        /** The same for the same notice shown again ([key] is the
         *  phone's), and another for a second purchase in the same words. */
        fun idOf(key: String, text: String): String = InboxWriter.digest("$key\n$text", 16)

        /** The minute of [millis] on this phone's clock. */
        fun minuteOf(millis: Long): String =
            SimpleDateFormat("yyyy-MM-dd'T'HH:mm", Locale.ROOT).format(Date(millis))

        /** Whether the person has allowed the phone's notices to be read. */
        fun allowed(context: Context): Boolean =
            context.packageName in NotificationManagerCompat.getEnabledListenerPackages(context)

        fun component(context: Context) = ComponentName(context, CardNotices::class.java)
    }
}
