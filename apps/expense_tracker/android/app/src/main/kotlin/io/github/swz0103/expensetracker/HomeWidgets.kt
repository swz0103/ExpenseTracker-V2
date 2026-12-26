package io.github.swz0103.expensetracker

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.widget.RemoteViews
import org.json.JSONObject
import java.io.File
import java.util.Calendar
import java.util.Locale

/**
 * The home-screen widgets a person can pick, each with its provider in the
 * manifest. The app calls them by these names in lower case
 * (`HomeWidgetKind` in lib/src/core/messages/widget_messages.dart).
 */
internal enum class WidgetKind(val provider: Class<out AppWidgetProvider>) {
    SUMMARY(SummaryWidget::class.java),
    BUDGET(QuickWidget::class.java),
    TODAY(TodayWidget::class.java),
    USUAL(UsualWidget::class.java),
    COMBINED(CombinedWidget::class.java),
    ;

    /** What the app calls it. */
    val id = name.lowercase()

    /** This widget showing [now], at every size it can take. */
    fun views(context: Context, now: WidgetNow): RemoteViews = when (this) {
        SUMMARY -> SummaryWidget.views(context, now.month, small = false)
        BUDGET -> SummaryWidget.views(context, now.month, small = true)
        TODAY -> TodayWidget.views(context, now)
        USUAL -> UsualWidget.views(context, now.usual)
        COMBINED -> CombinedWidget.views(context, now)
    }
}

/** What the widgets show now: the month's figures, and 一鍵記. */
internal class WidgetNow(val month: WidgetView.Shown, val usual: UsualView.Shown) {
    /** Whether something recorded with a tap is not in the figure yet. */
    val waits = usual.waiting != null && !month.hidden

    /** Under today's figure: what the app wrote, or that what was recorded
     *  with a tap is not in the figure until the app is opened. */
    val dayDetail = usual.waiting?.takeIf { !month.hidden } ?: month.dayDetail
}

/**
 * All the widgets together: drawn from the one snapshot the app left in
 * widget.json (lib/src/features/overview/model/home_widget.dart), read
 * once for all of them (review 155, R155-7). Off the main thread, but for
 * a widget just placed.
 */
internal object HomeWidgets {
    /** Shows the snapshot again on every widget on the home screen;
     *  [failed] once a tap on 一鍵記 could not be kept. One at a time, so
     *  what was read last is what is drawn last. */
    @Synchronized
    fun updateAll(context: Context, failed: Boolean = false) {
        val manager = AppWidgetManager.getInstance(context)
        WidgetView.drawPlaced(
            WidgetKind.entries.map { it to manager.getAppWidgetIds(ComponentName(context, it.provider)) },
            shown = { now(context, failed) },
            draw = { now, kind -> kind.views(context, now) },
        ) { ids, views -> for (id in ids) manager.updateAppWidget(id, views) }
    }

    /** Draws the widgets [ids] of [kind], just placed or asked for again. */
    fun update(context: Context, manager: AppWidgetManager, kind: WidgetKind, ids: IntArray) {
        val views = kind.views(context, now(context))
        for (id in ids) manager.updateAppWidget(id, views)
        WidgetMidnight.arm(context)
    }

    /** The kinds on the home screen now, as the app calls them. */
    fun placed(context: Context): List<String> {
        val manager = AppWidgetManager.getInstance(context) ?: return emptyList()
        return WidgetKind.entries
            .filter { manager.getAppWidgetIds(ComponentName(context, it.provider)).isNotEmpty() }
            .map { it.id }
    }

    /** Asks the phone to put the widget the app calls [id] on the home
     *  screen, which asks the person; false when its home screen takes
     *  none that way. */
    fun pin(context: Context, id: String?): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val kind = WidgetKind.entries.firstOrNull { it.id == id } ?: return false
        val manager = AppWidgetManager.getInstance(context) ?: return false
        return manager.isRequestPinAppWidgetSupported &&
            manager.requestPinAppWidget(ComponentName(context, kind.provider), null, null)
    }

    private fun now(context: Context, failed: Boolean = false): WidgetNow {
        val json = read(context)
        val today = today()
        val usual = UsualView.of(
            json?.optJSONObject("usual")?.let(UsualView::parse),
            WidgetTaps.waiting(context, today),
            failed,
        )
        val month = WidgetView.of(
            // With no figures chosen the snapshot holds 一鍵記 alone.
            json?.takeIf { it.has("month") }?.let(WidgetView::parse),
            currentMonth(),
            today,
        )
        return WidgetNow(month, usual)
    }

    private fun read(context: Context): JSONObject? = try {
        val file = File(context.filesDir, AppFiles.WIDGET)
        if (!file.exists()) null else JSONObject(file.readText())
    } catch (e: Exception) {
        null
    }

    /** This month on the phone's clock, as the snapshot names its own (2026-11). */
    private fun currentMonth(): String {
        val now = Calendar.getInstance()
        return "%04d-%02d".format(Locale.ROOT, now.get(Calendar.YEAR), now.get(Calendar.MONTH) + 1)
    }

    /** Today on the phone's clock, as the snapshot names its days ahead (2026-11-03). */
    fun today(): String {
        val now = Calendar.getInstance()
        return "%s-%02d".format(Locale.ROOT, currentMonth(), now.get(Calendar.DAY_OF_MONTH))
    }
}
