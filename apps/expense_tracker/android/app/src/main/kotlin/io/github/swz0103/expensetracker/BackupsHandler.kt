package io.github.swz0103.expensetracker

import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Starts or stops the background jobs: the one that delivers the backups
 * left in the outbox (BackupWorker.kt;
 * lib/src/app/android/background_backup_adapter.dart), and the one that
 * fetches the market's lists while the ledger needs them (MarketWorker.kt;
 * lib/src/app/android/market_cache_adapter.dart). Off the main thread
 * (AND-07, review 155 R155-7): scheduling reads background.json and asks
 * WorkManager, at every leaving of the app; one after the other, in the
 * order asked, so a job turned on then off ends off.
 */
class BackupsHandler(private val activity: FragmentActivity) : ChannelHandler {
    private val offMain = OffMain.serial(activity)

    override fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        val market = when (call.method) {
            "backgroundBackups" -> false
            "marketJob" -> true
            else -> return false
        }
        val context = activity.applicationContext
        val on = call.argument<Boolean>("on") == true
        offMain.answer(result, "backups") {
            if (market) MarketWorker.schedule(context, on) else BackupWorker.schedule(context, on)
            null
        }
        return true
    }
}
