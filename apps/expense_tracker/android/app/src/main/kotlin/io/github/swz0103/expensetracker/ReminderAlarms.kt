package io.github.swz0103.expensetracker

/**
 * The alarms behind the kept alerts and their request codes (D45). An
 * alert asked for on the minute gets two alarms at the same time: the
 * exact one, and an inexact twin (setAndAllowWhileIdle) that Android
 * keeps when it cancels the app's exact alarms because their permission
 * was taken away. Whichever goes off first posts the alert; the other
 * finds it posted ([ReminderGrace.Step.DONE]) and does nothing.
 *
 * Request codes: alert `i`'s alarm is `i`, the test notification's
 * [TEST_CODE], taps `[TAP_BASE] + i`, 「確認入帳」 `[CONFIRM_BASE] + i`,
 * the twins `[TWIN_BASE] + i`; [MOST_ALERTS] keeps them apart
 * (ReminderAlarmsTest checks the ranges never meet).
 *
 * A request code is a slot, and slots are reused: alert `i` today is
 * another alert than alert `i` yesterday, while yesterday's notification
 * may still be showing. Android tells PendingIntents apart by request code
 * and [android.content.Intent.filterEquals], not by extras, so the tap and
 * 「確認入帳」 of a notification also carry [alertUri], made from the alert
 * itself: a later alert in the same slot gets PendingIntents of its own
 * rather than rewriting the extras of the older notification's (review 56).
 */
object ReminderAlarms {
    /** The scheme of [alertUri]. */
    const val ALERT_SCHEME = "expensetracker"

    /** What a notification's tap opens, in [alertUri]. */
    const val TAP = "tap"

    /** What a notification's 「確認入帳」 does, in [alertUri]. */
    const val CONFIRM = "confirm"

    /**
     * The data of the PendingIntent that does [action] ([TAP], [CONFIRM])
     * for one alert, `expensetracker://alert/<action>/<key>`: [key] names
     * the alert (its id, tag, item and day), so two alerts never share it.
     */
    fun alertUri(action: String, key: String): String =
        "$ALERT_SCHEME://alert/$action/" + java.net.URLEncoder.encode(key, "UTF-8")

    /**
     * The key of an alert in [alertUri]: each of its names, after its
     * length, as `<length>:<name>`, so alerts that differ in any one of
     * them differ in it, whatever the names hold (review 60: doubling `|`
     * made ("a|", "b") and ("a", "|b") one key).
     */
    fun alertKey(id: String, tag: String, recurring: String, day: String): String =
        listOf(id, tag, recurring, day).joinToString("") { "${it.length}:$it" }

    /** The most alarms Android lets one app hold at once (Android 12 and
     *  later refuse more). */
    const val ANDROID_LIMIT = 500

    /** The test notification's alarm, apart from the kept alerts'. */
    const val TEST_CODE = 990

    /** The first request code of the alerts' taps, apart from the widget's. */
    const val TAP_BASE = 1000

    /** The first request code of the alerts' 「確認入帳」. */
    const val CONFIRM_BASE = 2000

    /** The first request code of the inexact twins. */
    const val TWIN_BASE = 3000

    /**
     * The most alerts armed at once: each may take two alarms, and the
     * test notification one more, all within [ANDROID_LIMIT]. The app
     * sends how many it asks for with each plan (ReminderTiming.most in
     * reminder_rules.dart); this only guards Android's limit.
     */
    const val MOST_ALERTS = (ANDROID_LIMIT - 1) / 2

    /**
     * How many of a plan's alerts are armed when the app asks for at most
     * [asked]: [asked], but never past [MOST_ALERTS] nor below none.
     */
    fun armable(asked: Int): Int = asked.coerceIn(0, MOST_ALERTS)

    /** How many of [given] alerts are left out when [asked] are armed. */
    fun leftOut(given: Int, asked: Int): Int = (given - armable(asked)).coerceAtLeast(0)

    /** The request code of alert [index]'s inexact twin. */
    fun twinCode(index: Int): Int = TWIN_BASE + index

    /** The request code of alert [index]'s tap. */
    fun tapCode(index: Int): Int = TAP_BASE + index

    /** The request code of alert [index]'s 「確認入帳」. */
    fun confirmCode(index: Int): Int = CONFIRM_BASE + index

    /** How many alarms [alerts] alerts take, [exact] or not. */
    fun alarms(alerts: Int, exact: Boolean): Int = if (exact) alerts * 2 else alerts
}
