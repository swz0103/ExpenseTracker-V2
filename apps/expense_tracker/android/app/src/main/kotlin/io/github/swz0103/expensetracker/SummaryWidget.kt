package io.github.swz0103.expensetracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Build
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject

/**
 * The home-screen widget 本月概況: the month's spending with 支出 and 收入
 * beside it, over its budget bar, and this week day by day where there is
 * room. Made smaller it keeps only what is left of the budget and the two
 * buttons, one row high or square. It shows what the app left in widget.json
 * (lib/src/features/overview/model/home_widget.dart) and never reads the
 * ledger. What may be shown on the home screen, locked or not, is the
 * app's decision alone: it writes only that, and the widget draws what is
 * written. With nothing written (no figures chosen in 設定 › 外觀, or
 * amounts hidden in the app) it says amounts are hidden, and a tap opens
 * the app where they are chosen; 支出 and 收入 open the app's composer, behind its lock.
 */
class SummaryWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        HomeWidgets.update(context, manager, WidgetKind.SUMMARY, ids)

    /** The last one taken off the home screen: no midnight redraw is left without a widget. */
    override fun onDisabled(context: Context) = WidgetMidnight.arm(context)

    internal companion object {
        /**
         * The widget at every size: from Android 12 the launcher picks the
         * largest that fits; before it, the full widget, or one row high
         * when [small] (預算剩多少, [QuickWidget]).
         */
        fun views(context: Context, shown: WidgetView.Shown, small: Boolean): RemoteViews {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
                return if (small) compact(context, shown, R.layout.quick_widget) else full(context, shown, week = true)
            }
            val room = WidgetRoom.of(context)
            return RemoteViews(
                mapOf(
                    SizeF(110f, 40f) to compact(context, shown, R.layout.quick_widget),
                    SizeF(110f, room.square()) to compact(context, shown, R.layout.widget_square),
                    // Wide, but too low for the month: the row, not the square.
                    SizeF(220f, 100f) to compact(context, shown, R.layout.quick_widget),
                    SizeF(220f, room.summary(week = false)) to full(context, shown, week = false),
                    SizeF(220f, room.summary(week = true)) to full(context, shown, week = true),
                ),
            )
        }

        private val bars = intArrayOf(R.id.bar0, R.id.bar1, R.id.bar2, R.id.bar3, R.id.bar4, R.id.bar5, R.id.bar6)
        private val todays = intArrayOf(R.id.today0, R.id.today1, R.id.today2, R.id.today3, R.id.today4, R.id.today5, R.id.today6)
        private val dots = intArrayOf(R.id.dot0, R.id.dot1, R.id.dot2, R.id.dot3, R.id.dot4, R.id.dot5, R.id.dot6)
        private val labels = intArrayOf(R.id.label0, R.id.label1, R.id.label2, R.id.label3, R.id.label4, R.id.label5, R.id.label6)

        private fun full(context: Context, shown: WidgetView.Shown, week: Boolean): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.summary_widget)
            // Light or dark as the phone is now (values-night).
            val accent = context.getColor(R.color.widget_accent)
            val day = context.getColor(R.color.widget_muted)
            views.setTextViewText(R.id.summary_title, shown.title)
            views.setTextViewText(R.id.summary_figure, shown.figure)
            // With no budget to stand beside, what is said of the month is
            // under its figure.
            val alone = shown.budget.isEmpty()
            views.setTextViewText(R.id.summary_budget, if (alone) shown.detail else shown.budget)
            views.setTextViewText(R.id.summary_detail, if (alone) "" else shown.detail)
            views.setTextColor(R.id.summary_detail, stateColor(context, shown.state))
            bar(views, R.id.summary_bar, shown)
            val days = shown.week?.takeIf { week }
            if (days == null) {
                views.setViewVisibility(R.id.week_box, View.GONE)
            } else {
                views.setViewVisibility(R.id.week_box, View.VISIBLE)
                views.setTextViewText(R.id.week_total, shown.weekTotal)
                views.visible(R.id.week_total, shown.weekTotal.isNotEmpty())
                for (i in 0 until 7) {
                    val share = days[i]
                    val today = i == shown.today
                    views.visible(dots[i], share < 0)
                    views.visible(bars[i], share >= 0 && !today)
                    views.visible(todays[i], share >= 0 && today)
                    // A day with nothing spent still shows a sliver.
                    val height = if (share <= 0) 0 else share.coerceIn(6, 100)
                    views.setProgressBar(if (today) todays[i] else bars[i], 100, height, false)
                    views.setTextColor(labels[i], if (today) accent else day)
                }
            }
            views.setOnClickPendingIntent(R.id.summary_body, bodyTap(context, shown, 6))
            views.setOnClickPendingIntent(R.id.summary_expense, MainActivity.opening(context, "expense", 4))
            views.setOnClickPendingIntent(R.id.summary_income, MainActivity.opening(context, "income", 5))
            return views
        }

        private fun compact(context: Context, shown: WidgetView.Shown, layout: Int): RemoteViews {
            val views = RemoteViews(context.packageName, layout)
            views.setTextViewText(R.id.short_label, shown.shortLabel)
            views.setTextColor(R.id.short_label, stateColor(context, shown.state))
            views.setTextViewText(R.id.short_figure, shown.shortFigure)
            bar(views, R.id.short_bar, shown)
            views.setOnClickPendingIntent(R.id.short_body, bodyTap(context, shown, 3))
            views.setOnClickPendingIntent(R.id.short_expense, MainActivity.opening(context, "expense", 1))
            views.setOnClickPendingIntent(R.id.short_income, MainActivity.opening(context, "income", 2))
            return views
        }

        /**
         * A tap on the widget's own face opens the app; with no figure to
         * show, where its figures are chosen (外觀與操作 › 桌面小工具).
         */
        fun bodyTap(context: Context, shown: WidgetView.Shown, code: Int): PendingIntent =
            MainActivity.opening(context, if (shown.hidden) "figures" else "", code)

        /** The month's budget bar in the view [id], with its pace mark. */
        fun bar(views: RemoteViews, id: Int, shown: WidgetView.Shown) {
            val progress = shown.progress
            if (progress == null) {
                views.setViewVisibility(id, View.GONE)
                return
            }
            views.setViewVisibility(id, View.VISIBLE)
            views.setProgressBar(id, 100, progress, false)
            views.setInt(id, "setSecondaryProgress", shown.pace ?: 0)
            fillBar(views, id, shown.state)
        }

        /**
         * The colour of the bar [id] for [state], as of the words beside it
         * ([stateColor]): 超支 is red. Always set, for a launcher keeps the
         * colour a bar had before. Android 11 and older cannot be told a
         * colour here: the bar stays blue, and the words say it.
         */
        fun fillBar(views: RemoteViews, id: Int, state: String) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
            views.setColorStateList(id, "setProgressTintList", WidgetView.barColor(state))
        }

        /**
         * The colour of the budget's words for [state], the id the app wrote
         * with them (status.dart): the app decides and words the state, the
         * widget only colours it.
         */
        fun stateColor(context: Context, state: String): Int = context.getColor(
            when (state) {
                "over" -> R.color.widget_expense
                "near" -> R.color.widget_near
                else -> R.color.widget_muted
            },
        )
    }
}

/** What 本月概況 shows for a snapshot; kept apart from Android to be tested. */
internal object WidgetView {
    /** The colour a budget bar is filled with in [state]. */
    fun barColor(state: String): Int =
        if (state == "over") R.color.widget_expense_button else R.color.widget_fill

    /**
     * Each kind of widget [placed] (with its ids on the home screen)
     * given the views [draw] makes of what is [shown], with [update]: what
     * is shown worked out once for all of them, and not at all when none
     * is placed.
     */
    fun <K, N, V> drawPlaced(
        placed: List<Pair<K, IntArray>>,
        shown: () -> N,
        draw: (N, K) -> V,
        update: (IntArray, V) -> Unit,
    ) {
        val now by lazy(LazyThreadSafetyMode.NONE, shown)
        for ((kind, ids) in placed) {
            if (ids.isEmpty()) continue
            update(ids, draw(now, kind))
        }
    }

    /**
     * A later day of the snapshot's month, as the app worked it out when
     * it wrote the snapshot (`ahead` in widget.json): the week, today's
     * place in it, the pace mark and the week's total that day with
     * nothing more recorded, and the month's [figures] as they stand that
     * day. This side does no calendar, pace or budget maths.
     */
    data class Ahead(
        val week: List<Int>?,
        val today: Int,
        val pace: Int?,
        val weekTotal: String,
        val figures: Figures? = null,
    )

    /**
     * The month's figures on a day ahead, a 預定 entry counted once its
     * day comes; null in a snapshot written before
     * the app worked them out per day, which then shows them as written.
     */
    data class Figures(
        val figure: String,
        val detail: String,
        val state: String,
        val progress: Int?,
        val shortLabel: String,
        val shortFigure: String,
        val day: Day? = null,
    )

    /**
     * 今天還能花 as the app worked it out for one day: its words and
     * figure, the line under it, how much of the day's share is used and
     * the state its words are coloured by.
     */
    data class Day(
        val label: String,
        val figure: String,
        val detail: String,
        val progress: Int?,
        val state: String,
    )

    /** What the widget says once the snapshot's month is over (`stale`). */
    data class Stale(val title: String, val figure: String, val detail: String)

    data class Snapshot(
        val month: String,
        val title: String,
        val figure: String,
        val detail: String,
        val progress: Int?,
        val budget: String = "",
        val pace: Int? = null,
        val week: List<Int>? = null,
        val weekTotal: String = "",
        val today: Int = -1,
        val shortLabel: String = title,
        val shortFigure: String = figure,
        val date: String = "",
        val state: String = "",
        val ahead: Map<String, Ahead> = emptyMap(),
        val stale: Stale? = null,
        val day: Day? = null,
    )

    data class Shown(
        val title: String,
        val figure: String,
        val detail: String,
        val progress: Int?,
        val budget: String = "",
        val pace: Int? = null,
        val week: List<Int>? = null,
        val weekTotal: String = "",
        val today: Int = -1,
        val shortLabel: String = title,
        val shortFigure: String = figure,
        val state: String = "",
        val dayLabel: String = shortLabel,
        val dayFigure: String = shortFigure,
        val dayDetail: String = "",
        val dayProgress: Int? = null,
        val dayState: String = state,
        /** No figure may be shown: the widget says so instead. */
        val hidden: Boolean = false,
        /** The snapshot's month is over: it only asks for the app. */
        val stale: Boolean = false,
    )

    private fun dayOf(json: JSONObject): Day? = if (!json.has("dayFigure")) null else Day(
        label = json.optString("dayLabel"),
        figure = json.optString("dayFigure"),
        detail = json.optString("dayDetail"),
        progress = if (json.isNull("dayProgress")) null else json.optInt("dayProgress"),
        state = json.optString("dayState"),
    )

    private fun weekOf(days: JSONArray?): List<Int>? =
        if (days == null || days.length() != 7) null else List(7) { days.optInt(it, -1) }

    /** A snapshot as the app wrote it; one from before the week, the days ahead or the words were added still reads. */
    fun parse(json: JSONObject): Snapshot {
        val title = json.optString("title")
        val figure = json.optString("figure")
        val ahead = mutableMapOf<String, Ahead>()
        json.optJSONObject("ahead")?.let { days ->
            for (day in days.keys()) {
                val shown = days.optJSONObject(day) ?: continue
                ahead[day] = Ahead(
                    week = weekOf(shown.optJSONArray("week")),
                    today = shown.optInt("today", -1),
                    pace = if (shown.isNull("pace")) null else shown.optInt("pace"),
                    weekTotal = shown.optString("weekTotal"),
                    figures = if (!shown.has("figure")) null else Figures(
                        figure = shown.optString("figure"),
                        detail = shown.optString("detail"),
                        state = shown.optString("state"),
                        progress = if (shown.isNull("progress")) null else shown.optInt("progress"),
                        shortLabel = shown.optString("shortLabel"),
                        shortFigure = shown.optString("shortFigure"),
                        day = dayOf(shown),
                    ),
                )
            }
        }
        val stale = json.optJSONObject("stale")?.let {
            Stale(it.optString("title"), it.optString("figure"), it.optString("detail"))
        }
        return Snapshot(
            month = json.optString("month"),
            title = title,
            figure = figure,
            detail = json.optString("detail"),
            progress = if (json.isNull("progress")) null else json.optInt("progress"),
            budget = json.optString("budget"),
            pace = if (json.isNull("pace")) null else json.optInt("pace"),
            week = weekOf(json.optJSONArray("week")),
            weekTotal = json.optString("weekTotal"),
            today = json.optInt("today", -1),
            shortLabel = json.optString("shortLabel", title),
            shortFigure = json.optString("shortFigure", figure),
            date = json.optString("date"),
            state = json.optString("state"),
            ahead = ahead,
            stale = stale,
            day = dayOf(json),
        )
    }

    /**
     * The snapshot as it stands in [month] on [today] (2026-11-03): one
     * from an earlier month says to open the app rather than show last
     * month's figures as this one's, in the words the app gave it. On a
     * later day than it was written, the week, its total, the pace mark
     * and the month's figures are those the app worked out for that day
     * ([Snapshot.ahead]); a day it did not work out (the clock turned
     * back) shows it as written, and so do the figures of a snapshot
     * written before they were worked out per day.
     */
    fun of(snapshot: Snapshot?, month: String, today: String? = null): Shown {
        // No snapshot: the app keeps none while no figure may be shown
        // (none chosen, or amounts hidden in the app). The widget says so,
        // and that a tap opens the app, rather than look empty.
        if (snapshot == null) {
            return Shown(
                NativeWords.WIDGET_HIDDEN_TITLE, NativeWords.WIDGET_HIDDEN, NativeWords.WIDGET_HIDDEN_OPEN, null,
                shortLabel = NativeWords.WIDGET_HIDDEN, shortFigure = NativeWords.WIDGET_HIDDEN_OPEN,
                hidden = true,
            )
        }
        if (snapshot.month != month) {
            val stale = snapshot.stale ?: Stale(
                NativeWords.WIDGET_STALE_TITLE,
                NativeWords.WIDGET_STALE_FIGURE,
                NativeWords.WIDGET_STALE_DETAIL,
            )
            return Shown(stale.title, stale.figure, stale.detail, null, dayDetail = stale.detail, stale = true)
        }
        val ahead = today?.let { snapshot.ahead[it] }
        val figures = ahead?.figures
        // A snapshot from before 今天還能花 has none of it: the month's
        // short figure stands in until the app is next opened.
        val day = if (figures != null) figures.day else snapshot.day
        val shown = Shown(
            title = snapshot.title,
            figure = figures?.figure ?: snapshot.figure,
            detail = figures?.detail ?: snapshot.detail,
            progress = (if (figures != null) figures.progress else snapshot.progress)?.coerceIn(0, 100),
            budget = snapshot.budget,
            pace = (if (ahead != null) ahead.pace else snapshot.pace)?.coerceIn(0, 100),
            week = if (ahead != null) ahead.week else snapshot.week,
            weekTotal = ahead?.weekTotal ?: snapshot.weekTotal,
            today = ahead?.today ?: snapshot.today,
            shortLabel = figures?.shortLabel ?: snapshot.shortLabel,
            shortFigure = figures?.shortFigure ?: snapshot.shortFigure,
            state = figures?.state ?: snapshot.state,
        )
        if (day == null) return shown
        return shown.copy(
            dayLabel = day.label,
            dayFigure = day.figure,
            dayDetail = day.detail,
            dayProgress = day.progress?.coerceIn(0, 100),
            dayState = day.state,
        )
    }
}
