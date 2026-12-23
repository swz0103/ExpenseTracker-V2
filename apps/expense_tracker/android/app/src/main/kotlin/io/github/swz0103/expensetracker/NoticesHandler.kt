package io.github.swz0103.expensetracker

import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Build
import android.provider.Settings
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Whether the phone lets [CardNotices] read its notices, and the phone's
 * settings where the person turns that on or off: no app can do it itself
 * (lib/src/app/android/notice_adapter.dart).
 */
class NoticesHandler(private val activity: FragmentActivity) : ChannelHandler {
    override fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "noticesAllowed" -> result.success(CardNotices.allowed(activity))
            "openNoticeSettings" -> {
                if (!open(own()) && !open(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))) {
                    result.error("no-settings", "No page to allow it on.", null)
                } else {
                    result.success(null)
                }
            }
            else -> return false
        }
        return true
    }

    /** This app's own switch, on Android 11 and later; before, only the
     *  list of all apps. */
    private fun own(): Intent? =
        if (Build.VERSION.SDK_INT < 30) {
            null
        } else {
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS).putExtra(
                Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                CardNotices.component(activity).flattenToString(),
            )
        }

    /** Whether [page] was there to open. */
    private fun open(page: Intent?): Boolean {
        try {
            activity.startActivity(page ?: return false)
            return true
        } catch (e: ActivityNotFoundException) {
            return false
        } catch (e: SecurityException) {
            return false
        }
    }
}
