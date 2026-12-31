package io.github.swz0103.expensetracker

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Build
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews

/**
 * The home-screen widget 今天和本月: 今天還能花 with 支出 and 收入 beside it,
 * the month's budget bar and figures in one line, and three of 一鍵記.
 */
class CombinedWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        HomeWidgets.update(context, manager, WidgetKind.COMBINED, ids)

    /** The last one taken off the home screen ([WidgetMidnight]). */
    override fun onDisabled(context: Context) = WidgetMidnight.arm(context)

    internal companion object {
        /** How many of 一鍵記 it has room for at most, side by side. */
        const val USUAL = 3

        /** At every size: from Android 12 as much of it as there is room
         *  for: today, the month, 一鍵記, and its line; before it, whole. */
        fun views(context: Context, now: WidgetNow): RemoteViews {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return drawn(context, now, USUAL, line = true, bar = true)
            val room = WidgetRoom.of(context)
            return RemoteViews(
                buildMap {
                    put(SizeF(220f, room.today()), drawn(context, now, 0, line = false, bar = false))
                    put(
                        SizeF(220f, room.combined(usual = false, line = false)),
                        drawn(context, now, 0, line = false, bar = true),
                    )
                    for (most in 2..USUAL) for (line in listOf(false, true)) {
                        val width = if (most == 2) 220f else room.widthOf(most, flat = true)
                        put(SizeF(width, room.combined(usual = true, line)), drawn(context, now, most, line, bar = true))
                    }
                },
            )
        }

        private fun drawn(context: Context, now: WidgetNow, most: Int, line: Boolean, bar: Boolean): RemoteViews {
            val usual = most > 0
            val views = RemoteViews(context.packageName, R.layout.combined_widget)
            val month = now.month
            TodayWidget.fill(views, context, now)
            // Only what the figure leaves out; what today spent, the app says.
            views.visible(R.id.today_detail, now.waits || month.stale)
            // Where there is no room for both, what was just recorded, with
            // 「復原」, stands in the place of the month's line. With no
            // figure to show, today's lines alone say so.
            val told = usual && !line && now.usual.told
            SummaryWidget.bar(views, R.id.month_bar, month)
            if (told || !bar) views.visible(R.id.month_bar, false)
            views.visible(R.id.month_side, bar && !month.hidden && !month.stale && !told)
            views.setTextViewText(R.id.month_title, month.title)
            views.setTextViewText(R.id.month_figure, month.figure)
            views.setTextViewText(R.id.month_detail, month.detail)
            views.setTextColor(R.id.month_detail, SummaryWidget.stateColor(context, month.state))
            views.visible(R.id.usual_box, usual)
            views.visible(R.id.usual_head, line || told)
            UsualWidget.fill(views, context, now.usual, UsualWidget.PLACES.take(USUAL), most)
            views.setOnClickPendingIntent(R.id.combined_body, SummaryWidget.bodyTap(context, month, 10))
            views.setOnClickPendingIntent(R.id.combined_expense, MainActivity.opening(context, "expense", 11))
            views.setOnClickPendingIntent(R.id.combined_income, MainActivity.opening(context, "income", 12))
            return views
        }
    }
}
