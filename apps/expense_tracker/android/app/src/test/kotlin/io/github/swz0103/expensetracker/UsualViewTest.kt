package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** 一鍵記: what it says once something was recorded, and what 復原 takes back. */
class UsualViewTest {
    private fun item(entry: String, name: String) =
        UsualView.Item(entry, name, "65", "記 $name 65", "記好了：$name 65")

    private val usual = UsualView.Usual(
        title = "一鍵記",
        items = listOf(item("a", "早餐店"), item("b", "捷運")),
        empty = "同一筆記過 3 次，就會列在這裡",
        many = "記好了 %s 筆",
        failed = "沒記到，打開 App 再記",
        waiting = "打開 App 才會算進去",
        undo = "復原",
    )

    private fun tap(entry: String, at: Long) =
        WidgetTaps.of(listOf(WidgetTaps.nameOf(DAY, at, entry)), DAY).single()

    @Test
    fun nothingRecordedItIsNamedAndNothingIsToBeUndone() {
        val shown = UsualView.of(usual, emptyList())
        assertEquals(usual.items, shown.items)
        assertEquals("一鍵記", shown.line)
        assertEquals(null, shown.undoes)
        assertEquals(null, shown.waiting)
        assertFalse(shown.told)
    }

    @Test
    fun oneRecordedIsSaidAndCanBeTakenBack() {
        val tap = tap("b", 1000)
        val shown = UsualView.of(usual, listOf(tap))
        assertEquals("記好了：捷運 65", shown.line)
        assertEquals(tap.name, shown.undoes)
        assertEquals("復原", shown.undo)
        assertEquals("打開 App 才會算進去", shown.waiting)
        assertTrue(shown.told)
    }

    @Test
    fun moreAreCountedAndTheLastIsTheOneTakenBack() {
        val taps = listOf(tap("b", 1000), tap("a", 9000))
        val shown = UsualView.of(usual, taps)
        assertEquals("記好了 2 筆", shown.line)
        assertEquals(taps.last().name, shown.undoes)
    }

    @Test
    fun oneNoLongerListedIsOnlyCounted() {
        assertEquals("記好了 1 筆", UsualView.of(usual, listOf(tap("gone", 1000))).line)
    }

    @Test
    fun aTapThatCouldNotBeKeptSaysSo() {
        val shown = UsualView.of(usual, emptyList(), failed = true)
        assertEquals("沒記到，打開 App 再記", shown.line)
        // Said even where there is no room for the line as a heading.
        assertTrue(shown.failed && shown.told)
    }

    @Test
    fun beforeTheAppWroteAnyTheLayoutsOwnWordsStay() {
        val shown = UsualView.of(null, listOf(tap("a", 1000)))
        assertEquals(emptyList<UsualView.Item>(), shown.items)
        assertEquals(null, shown.line)
        assertEquals(null, shown.empty)
        assertEquals(null, shown.undoes)
    }

    @Test
    fun todaysFigureSaysWhenATapIsNotInItYet() {
        val month = WidgetView.Shown("12 月支出", "12,345", "", 62, dayDetail = "今天花了 300")
        val tapped = UsualView.of(usual, listOf(tap("a", 1000)))
        assertEquals("今天花了 300", WidgetNow(month, UsualView.of(usual, emptyList())).dayDetail)
        assertEquals("打開 App 才會算進去", WidgetNow(month, tapped).dayDetail)
        assertTrue(WidgetNow(month, tapped).waits)
        assertFalse(WidgetNow(month, UsualView.of(usual, emptyList())).waits)
        // With no figure there is none it is missing from.
        val hidden = month.copy(dayDetail = "", hidden = true)
        assertEquals("", WidgetNow(hidden, tapped).dayDetail)
        assertFalse(WidgetNow(hidden, tapped).waits)
    }

    @Test
    fun aTapsNameIsOneTheInboxTakesAndReadsBack() {
        val name = WidgetTaps.nameOf(DAY, 1766440000123, "entry-1")
        assertTrue(name, InboxWriter.names(name))
        // The entry's id is not in it: a name says nothing without the book.
        assertFalse(name, name.contains("entry-1"))
        val tap = WidgetTaps.of(listOf(name), DAY).single()
        assertEquals(WidgetTaps.Tap(name, 1766440000123, WidgetTaps.digest("entry-1")), tap)
    }

    @Test
    fun onlyThatDaysTapsAreReadInTheirOrder() {
        val names = listOf(
            WidgetTaps.nameOf(DAY, 20000, "a"),
            WidgetTaps.nameOf(DAY, 9000, "b"),
            WidgetTaps.nameOf("2026-12-21", 1000, "a"),
            // A notification's items are not the widget's to take back.
            InboxWriter.nameOf(DAY, "nudge"),
            "1795051800000-123456.json",
        )
        assertEquals(listOf(9000L, 20000L), WidgetTaps.of(names, DAY).map { it.at })
    }

    @Test
    fun aSecondTapWithinASecondIsTheFirstOnesBounce() {
        val taps = listOf(tap("a", 5000))
        assertTrue(WidgetTaps.bounced(taps, "a", 5000))
        assertTrue(WidgetTaps.bounced(taps, "a", 5999))
        assertFalse(WidgetTaps.bounced(taps, "a", 6000))
        // Another entry, or a clock turned back, is no bounce.
        assertFalse(WidgetTaps.bounced(taps, "b", 5500))
        assertFalse(WidgetTaps.bounced(taps, "a", 4000))
    }

    private companion object {
        const val DAY = "2026-12-22"
    }
}
