package io.github.swz0103.expensetracker

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Build
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews

/**
 * The home-screen widget 今天和本月: 今天還能花 beside the month's spending,
 * the month's budget bar, three of 一鍵記, and 支出 and 收入 at the foot.
 */
class CombinedWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        HomeWidgets.update(context, manager, WidgetKind.COMBINED, ids)

    /** The last one taken off the home screen ([WidgetMidnight]). */
    override fun onDisabled(context: Context) = WidgetMidnight.arm(context)

    internal companion object {
        /** How many of 一鍵記 it has room for, side by side. */
        const val USUAL = 3

        /** At every size: from Android 12 without 一鍵記 where it is too
         *  low for it; before it, whole. */
        fun views(context: Context, now: WidgetNow): RemoteViews {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return drawn(context, now, usual = true)
            return RemoteViews(
                mapOf(
                    SizeF(220f, 150f) to drawn(context, now, usual = false),
                    SizeF(220f, 240f) to drawn(context, now, usual = true),
                ),
            )
        }

        private fun drawn(context: Context, now: WidgetNow, usual: Boolean): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.combined_widget)
            val month = now.month
            TodayWidget.fill(views, context, now)
            // With no figure to show, the left side alone says so.
            views.visible(R.id.month_side, !month.hidden)
            views.setTextViewText(R.id.month_title, month.title)
            views.setTextViewText(R.id.month_figure, month.figure)
            views.setTextViewText(R.id.month_detail, month.detail)
            views.setTextColor(R.id.month_detail, SummaryWidget.stateColor(context, month.state))
            SummaryWidget.bar(views, R.id.month_bar, month)
            // Not gone: 支出 and 收入 stay at the foot.
            views.setViewVisibility(R.id.usual_box, if (usual) View.VISIBLE else View.INVISIBLE)
            UsualWidget.fill(views, context, now.usual, UsualWidget.PLACES.take(USUAL), USUAL)
            views.setOnClickPendingIntent(R.id.combined_body, MainActivity.opening(context, "", 10))
            views.setOnClickPendingIntent(R.id.usual_line, MainActivity.opening(context, "", 10))
            views.setOnClickPendingIntent(R.id.usual_empty, MainActivity.opening(context, "", 10))
            views.setOnClickPendingIntent(R.id.combined_expense, MainActivity.opening(context, "expense", 11))
            views.setOnClickPendingIntent(R.id.combined_income, MainActivity.opening(context, "income", 12))
            return views
        }
    }
}
