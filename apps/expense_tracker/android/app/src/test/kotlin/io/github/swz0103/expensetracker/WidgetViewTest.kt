package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** 本月概況 shows this month's snapshot, and never last month's as this one's. */
class WidgetViewTest {
    private val week = listOf(0, 0, 100, -1, -1, -1, -1)
    private val snapshot = WidgetView.Snapshot(
        "2026-10", "10 月支出", "12,345", "剩 7,655", 62,
        budget = "預算 20,000", pace = 65, week = week, weekTotal = "12,345", today = 2,
        shortLabel = "10 月預算剩", shortFigure = "7,655",
    )

    @Test
    fun thisMonthsSnapshotIsShownAsWritten() {
        assertEquals(
            WidgetView.Shown(
                "10 月支出", "12,345", "剩 7,655", 62,
                budget = "預算 20,000", pace = 65, week = week, weekTotal = "12,345", today = 2,
                shortLabel = "10 月預算剩", shortFigure = "7,655",
            ),
            WidgetView.of(snapshot, "2026-10"),
        )
    }

    @Test
    fun aSnapshotWithoutTheWeekStillShows() {
        val shown = WidgetView.of(WidgetView.Snapshot("2026-10", "10 月預算", "已用 62%", "", 62), "2026-10")
        assertEquals(null, shown.week)
        assertEquals("10 月預算", shown.shortLabel)
        assertEquals("已用 62%", shown.shortFigure)
    }

    @Test
    fun anOlderMonthAsksForTheApp() {
        val shown = WidgetView.of(snapshot, "2026-11")
        assertEquals("—", shown.figure)
        assertEquals(null, shown.progress)
        assertEquals(null, shown.week)
        assertEquals("—", shown.shortFigure)
        assertTrue(shown.stale)
        assertFalse(WidgetView.of(snapshot, "2026-10").stale)
    }

    @Test
    fun theBudgetStateTheAppWroteIsKept() {
        val over = snapshot.copy(detail = "超支 2,345", shortLabel = "10 月超支", state = "over")
        assertEquals("over", WidgetView.of(over, "2026-10").state)
        assertEquals("", WidgetView.of(snapshot, "2026-10").state)
    }

    @Test
    fun withoutASnapshotItSaysAmountsAreHiddenAndATapOpensTheApp() {
        assertEquals(
            WidgetView.Shown(
                "Extra 記帳", "已隱藏金額", "點此打開", null,
                shortLabel = "已隱藏金額", shortFigure = "點此打開",
                hidden = true,
            ),
            WidgetView.of(null, "2026-10", "2026-10-20"),
        )
    }

    @Test
    fun withoutASnapshotNoFigureBarOrWeekIsDrawn() {
        val shown = WidgetView.of(null, "2026-10")
        assertEquals(null, shown.progress)
        assertEquals(null, shown.pace)
        assertEquals(null, shown.week)
        assertEquals("", shown.budget)
        assertEquals("", shown.weekTotal)
        assertEquals("", shown.state)
    }

    @Test
    fun progressStaysWithinTheBar() {
        val shown = WidgetView.of(snapshot.copy(progress = 140, pace = 120), "2026-10")
        assertEquals(100, shown.progress)
        assertEquals(100, shown.pace)
    }

    @Test
    fun onlyAnOverspentBudgetFillsItsBarRed() {
        assertEquals(R.color.widget_expense_button, WidgetView.barColor("over"))
        for (state in listOf("", "within", "near")) {
            assertEquals(R.color.widget_fill, WidgetView.barColor(state))
        }
    }

    // Written on Tuesday 2026-10-20: Sunday and Monday nothing, Tuesday
    // the most. The days ahead as the app worked them out (home_widget.dart).
    private val written = snapshot.copy(
        date = "2026-10-20",
        ahead = mapOf(
            "2026-10-22" to WidgetView.Ahead(listOf(0, 0, 100, 0, 0, -1, -1), 4, 71, "12,345"),
            "2026-10-28" to WidgetView.Ahead(listOf(0, 0, 0, 0, -1, -1, -1), 3, 90, "0"),
        ),
        stale = WidgetView.Stale("本月概況", "—", "打開 App 更新本月數字"),
    )

    @Test
    fun laterThatWeekTheDayAheadIsShown() {
        val shown = WidgetView.of(written, "2026-10", "2026-10-22")
        assertEquals(listOf(0, 0, 100, 0, 0, -1, -1), shown.week)
        assertEquals(4, shown.today)
        assertEquals("12,345", shown.weekTotal)
        assertEquals(71, shown.pace)
        // A snapshot from before the figures were worked out per day:
        // they stay as written.
        assertEquals("12,345", shown.figure)
    }

    @Test
    fun aNewWeekIsTheAppsToo() {
        val shown = WidgetView.of(written, "2026-10", "2026-10-28")
        assertEquals(listOf(0, 0, 0, 0, -1, -1, -1), shown.week)
        assertEquals(3, shown.today)
        assertEquals("0", shown.weekTotal)
    }

    @Test
    fun aDayTheAppDidNotWorkOutShowsTheSnapshotAsWritten() {
        assertEquals(week, WidgetView.of(written, "2026-10", "2026-10-20").week)
        assertEquals(week, WidgetView.of(written, "2026-10", "2026-10-19").week)
        assertEquals(week, WidgetView.of(snapshot, "2026-10", "2026-10-22").week)
        assertEquals(65, WidgetView.of(snapshot, "2026-10", "2026-10-22").pace)
    }

    // Written on 2026-10-20 with 8,000 due (預定) on the 22nd: that day
    // the app worked out the month overspent (review 113, R113-1).
    private val due = written.copy(
        ahead = written.ahead + (
            "2026-10-22" to WidgetView.Ahead(
                listOf(0, 0, 100, 0, 65, -1, -1), 4, 71, "20,345",
                WidgetView.Figures("20,345", "超支 345", "over", 100, "10 月超支", "345"),
            )
        ),
    )

    @Test
    fun onADayAheadTheFiguresTheAppWorkedOutForItAreShown() {
        assertEquals(
            WidgetView.Shown(
                "10 月支出", "20,345", "超支 345", 100,
                budget = "預算 20,000", pace = 71, week = listOf(0, 0, 100, 0, 65, -1, -1),
                weekTotal = "20,345", today = 4,
                shortLabel = "10 月超支", shortFigure = "345", state = "over",
            ),
            WidgetView.of(due, "2026-10", "2026-10-22"),
        )
        // The day written, and a day without them, keep the snapshot's.
        assertEquals("12,345", WidgetView.of(due, "2026-10", "2026-10-20").figure)
        assertEquals("剩 7,655", WidgetView.of(due, "2026-10", "2026-10-28").detail)
    }

    @Test
    fun aDayAheadWithoutABudgetDrawsNoBar() {
        val none = written.copy(
            ahead = mapOf(
                "2026-10-22" to WidgetView.Ahead(
                    listOf(0, 0, 100, 0, 65, -1, -1), 4, null, "20,345",
                    WidgetView.Figures("20,345", "沒有設定每月總預算", "", null, "10 月支出", "20,345"),
                ),
            ),
        )
        val shown = WidgetView.of(none, "2026-10", "2026-10-22")
        assertEquals(null, shown.progress)
        assertEquals("20,345", shown.shortFigure)
    }

    @Test
    fun anOlderMonthSaysWhatTheAppGaveIt() {
        val shown = WidgetView.of(written.copy(stale = WidgetView.Stale("A", "B", "C")), "2026-11")
        assertEquals("A", shown.title)
        assertEquals("B", shown.figure)
        assertEquals("C", shown.detail)
    }

    private val today = WidgetView.Day("今天還能花", "500", "今天花了 300", 38, "")

    @Test
    fun todaysFiguresAreThoseOfTheDayShown() {
        val dayBefore = due.copy(day = today)
        val shown = WidgetView.of(dayBefore, "2026-10", "2026-10-20")
        assertEquals("今天還能花", shown.dayLabel)
        assertEquals("500", shown.dayFigure)
        assertEquals("今天花了 300", shown.dayDetail)
        assertEquals(38, shown.dayProgress)
        // On a day ahead, that day's: yesterday's never pass for it.
        val ahead = dayBefore.ahead.getValue("2026-10-22")
        val next = WidgetView.Day("10 月超支", "345", "今天花了 8,000", 140, "over")
        val later = WidgetView.of(
            dayBefore.copy(
                ahead = mapOf("2026-10-22" to ahead.copy(figures = ahead.figures?.copy(day = next))),
            ),
            "2026-10",
            "2026-10-22",
        )
        assertEquals("10 月超支", later.dayLabel)
        assertEquals("over", later.dayState)
        assertEquals(100, later.dayProgress)
    }

    @Test
    fun aSnapshotFromBeforeTodaysFiguresShowsTheShortOnes() {
        val shown = WidgetView.of(snapshot, "2026-10")
        assertEquals("10 月預算剩", shown.dayLabel)
        assertEquals("7,655", shown.dayFigure)
        assertEquals(null, shown.dayProgress)
        assertEquals(false, shown.hidden)
    }

    @Test
    fun anOlderMonthShowsNoneOfItsTodays() {
        val shown = WidgetView.of(written.copy(day = today), "2026-11", "2026-11-01")
        assertEquals("—", shown.dayFigure)
        assertEquals("打開 App 更新本月數字", shown.dayDetail)
        assertEquals(null, shown.dayProgress)
    }

    @Test
    fun widgetJsonIsReadOnceForBothKindsAndNotAtAllForNone() {
        // Review 155 R155-7: 本月概況 and 預算剩多少 both placed read the
        // file once; each kind still gets its own views.
        var reads = 0
        val drawn = mutableListOf<Pair<List<Int>, Boolean>>()
        fun refresh(placed: List<Pair<Boolean, IntArray>>) = WidgetView.drawPlaced(
            placed,
            shown = {
                reads++
                WidgetView.of(snapshot, "2026-10")
            },
            draw = { shown, small -> small to shown },
        ) { ids, views -> drawn.add(ids.toList() to views.first) }
        refresh(listOf(false to intArrayOf(1, 2), true to intArrayOf(3)))
        assertEquals(1, reads)
        assertEquals(listOf(listOf(1, 2) to false, listOf(3) to true), drawn)
        refresh(listOf(false to intArrayOf(), true to intArrayOf()))
        assertEquals(1, reads)
    }
}
