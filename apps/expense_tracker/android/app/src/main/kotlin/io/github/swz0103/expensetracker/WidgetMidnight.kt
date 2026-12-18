package io.github.swz0103.expensetracker

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import java.util.Calendar
import java.util.TimeZone

/**
 * Shows the home-screen widgets again once a day, just after midnight on
 * the phone's clock: what they show changes only when the day does (a
 * new day's week and figures, from the days ahead the app worked out, or
 * a new month), and the app redraws them itself whenever the ledger
 * changes. One alarm, not on the minute and not waking the phone: it goes
 * off when the phone is next awake after midnight, which is when the home
 * screen can be seen. No permission is needed for it. Armed while a
 * widget is placed: when one is drawn, when the app refreshes them, after
 * a restart and when the clock or time zone changes (RestartReceiver).
 */
class WidgetMidnight : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION) return
        ReceiverWork.of(this) {
            SummaryWidget.updateAll(context)
            arm(context)
        }
    }

    companion object {
        /** The alarm's own action, so nothing else is taken for it. */
        const val ACTION = "io.github.swz0103.expensetracker.WIDGET_MIDNIGHT"

        /** How long after midnight Android may hold the alarm, to go off with others (10 minutes). */
        const val WINDOW = 10 * 60 * 1000L

        /**
         * The first moment of the day after the one [now] falls on in
         * [zone]: local midnight, or the first time that day has when its
         * clocks jump forward over midnight.
         */
        fun nextMidnight(now: Long, zone: TimeZone): Long {
            val day = Calendar.getInstance(zone)
            day.timeInMillis = now
            day.add(Calendar.DAY_OF_MONTH, 1)
            day.set(Calendar.HOUR_OF_DAY, 0)
            day.set(Calendar.MINUTE, 0)
            day.set(Calendar.SECOND, 0)
            day.set(Calendar.MILLISECOND, 0)
            return day.timeInMillis
        }

        /**
         * Sets the alarm for the next midnight on the phone's clock, in
         * place of the one set before; with no widget placed, takes it
         * away instead.
         */
        fun arm(context: Context) {
            val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val pending = pending(context)
            if (!placed(context)) {
                alarms.cancel(pending)
                return
            }
            val at = nextMidnight(System.currentTimeMillis(), TimeZone.getDefault())
            alarms.setWindow(AlarmManager.RTC, at, WINDOW, pending)
        }

        /** Whether a widget of either kind is on the home screen. */
        private fun placed(context: Context): Boolean {
            val manager = AppWidgetManager.getInstance(context) ?: return false
            return listOf(SummaryWidget::class.java, QuickWidget::class.java).any {
                manager.getAppWidgetIds(ComponentName(context, it)).isNotEmpty()
            }
        }

        private fun pending(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, WidgetMidnight::class.java).setAction(ACTION),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
