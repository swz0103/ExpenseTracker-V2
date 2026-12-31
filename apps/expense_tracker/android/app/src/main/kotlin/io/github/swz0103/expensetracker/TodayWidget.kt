package io.github.swz0103.expensetracker

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Build
import android.util.SizeF
import android.widget.RemoteViews

/**
 * The home-screen widget 今天還能花: what today may still take of the
 * month's budget, as the app worked it out for each day (`todayFace` in
 * widget_today.dart). One row high it is that figure alone; higher, what
 * today has spent, and how much of today's share that is. A tap opens
 * 預算管理, or, with no figure to show, where the figures are chosen.
 */
class TodayWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        HomeWidgets.update(context, manager, WidgetKind.TODAY, ids)

    /** The last one taken off the home screen ([WidgetMidnight]). */
    override fun onDisabled(context: Context) = WidgetMidnight.arm(context)

    internal companion object {
        fun views(context: Context, now: WidgetNow): RemoteViews {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
                return drawn(context, now, detail = false, bar = false)
            }
            return RemoteViews(
                mapOf(
                    SizeF(110f, 40f) to drawn(context, now, detail = false, bar = false),
                    SizeF(110f, 76f) to drawn(context, now, detail = true, bar = false),
                    SizeF(110f, 100f) to drawn(context, now, detail = true, bar = true),
                ),
            )
        }

        private fun drawn(context: Context, now: WidgetNow, detail: Boolean, bar: Boolean): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.today_widget)
            val shown = now.month
            fill(views, context, now)
            views.visible(R.id.today_detail, detail && now.dayDetail.isNotEmpty())
            views.visible(R.id.today_bar, bar && shown.dayProgress != null)
            views.setProgressBar(R.id.today_bar, 100, shown.dayProgress ?: 0, false)
            SummaryWidget.fillBar(views, R.id.today_bar, shown.dayState)
            views.setOnClickPendingIntent(
                R.id.today_body,
                if (shown.hidden) SummaryWidget.bodyTap(context, shown, 8) else MainActivity.opening(context, "budgets", 9),
            )
            return views
        }

        /** Today's three lines, shared with [CombinedWidget]. */
        fun fill(views: RemoteViews, context: Context, now: WidgetNow) {
            val shown = now.month
            views.setTextViewText(R.id.today_label, shown.dayLabel)
            views.setTextColor(R.id.today_label, SummaryWidget.stateColor(context, shown.dayState))
            views.setTextViewText(R.id.today_figure, shown.dayFigure)
            views.setTextViewText(R.id.today_detail, now.dayDetail)
        }
    }
}
