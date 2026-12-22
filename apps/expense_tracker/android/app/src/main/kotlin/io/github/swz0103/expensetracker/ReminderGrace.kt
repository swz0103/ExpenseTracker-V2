package io.github.swz0103.expensetracker

import java.util.Calendar
import java.util.TimeZone

/**
 * What becomes of a kept alert at a given moment: the one rule applied
 * when the plan is handed over, at each re-arm (restart, app update,
 * time zone or clock change, alarms on the minute allowed) and when its
 * alarm goes off. The app decides each alert's time and grace window
 * (reminder_rules.dart); this only compares them with the clock.
 */
object ReminderGrace {
    enum class Step {
        /** Still to come: its alarm is set. */
        ARM,

        /** Its time passed no longer ago than its grace: posted now, once. */
        POST_NOW,

        /** As [POST_NOW], but in the quiet hours: its alarm is set for
         *  their end. */
        WAIT,

        /** Its time passed longer ago than its grace: dropped. */
        DROP,

        /** Posted already: nothing more. */
        DONE,
    }

    /**
     * The step for an alert due at [at] with a grace of [grace]
     * milliseconds, at [now]; [posted] when it was posted before, and
     * [quiet] when nothing of its kind is posted at this hour.
     */
    fun step(at: Long, grace: Long, now: Long, posted: Boolean, quiet: Boolean = false): Step = when {
        posted -> Step.DONE
        at > now -> Step.ARM
        now - at > grace -> Step.DROP
        quiet -> Step.WAIT
        else -> Step.POST_NOW
    }

    /**
     * When the quiet hours [now] is in are over: the next time the clock
     * in [zone] reads the hour [until]. They begin at the hour [from], and
     * may go past midnight. Null outside them, and with none.
     */
    fun quietEnd(now: Long, from: Int, until: Int, zone: TimeZone = TimeZone.getDefault()): Long? {
        if (from == until) return null
        val clock = Calendar.getInstance(zone).apply { timeInMillis = now }
        val hour = clock.get(Calendar.HOUR_OF_DAY)
        val inside = if (from < until) hour in from until until else hour >= from || hour < until
        if (!inside) return null
        clock.set(Calendar.HOUR_OF_DAY, until)
        clock.set(Calendar.MINUTE, 0)
        clock.set(Calendar.SECOND, 0)
        clock.set(Calendar.MILLISECOND, 0)
        if (clock.timeInMillis <= now) clock.add(Calendar.DAY_OF_MONTH, 1)
        return clock.timeInMillis
    }

    /**
     * Posts an alert with [show] and, only when it did post, remembers it
     * with [markPosted]: an alert that could not be posted (notifications
     * off, no channel) stays due within its grace. True when posted.
     */
    fun postOnce(show: () -> Boolean, markPosted: () -> Unit): Boolean {
        val shown = show()
        if (shown) markPosted()
        return shown
    }

    /** Of the ids posted before, those the new plan still holds. */
    fun keptPosted(posted: Set<String>, planned: Collection<String>): Set<String> =
        posted.intersect(planned.toSet())
}
