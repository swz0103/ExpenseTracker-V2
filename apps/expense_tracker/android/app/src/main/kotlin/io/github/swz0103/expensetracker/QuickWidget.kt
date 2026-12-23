package io.github.swz0103.expensetracker

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context

/**
 * The home-screen widget 預算剩多少: 本月概況 one row high
 * (SummaryWidget.kt), with 記支出 and 記收入; it grows into it.
 */
class QuickWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        HomeWidgets.update(context, manager, WidgetKind.BUDGET, ids)

    /** The last one taken off the home screen ([WidgetMidnight]). */
    override fun onDisabled(context: Context) = WidgetMidnight.arm(context)
}
