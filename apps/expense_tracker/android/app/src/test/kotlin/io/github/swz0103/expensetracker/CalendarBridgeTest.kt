package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The app's events are found again by the key on their last line. */
class CalendarBridgeTest {
    // As the app hands it over (CalendarSync.mark).
    private val mark = "記帳本#"

    @Test
    fun aDescriptionGivesBackItsNoteAndKey() {
        val written = CalendarBridge.describe("定期交易，扣款帳戶：銀行", "r:gym:2026-12-5", mark)
        assertEquals("定期交易，扣款帳戶：銀行\n記帳本#r:gym:2026-12-5", written)
        assertEquals("定期交易，扣款帳戶：銀行" to "r:gym:2026-12-5", CalendarBridge.split(written, mark))
    }

    @Test
    fun aNoteOfManyLinesKeepsThem() {
        val written = CalendarBridge.describe("第一行\n第二行", "c:card:2026-11-5", mark)
        assertEquals("第一行\n第二行" to "c:card:2026-11-5", CalendarBridge.split(written, mark))
    }

    @Test
    fun aBatchTakesTheFirstChangesThatFitAndNoneAfterThem() {
        assertEquals(0, CalendarBridge.fitting(emptyList()))
        assertEquals(10, CalendarBridge.fitting(List(10) { 4 }))
        // 450 operations at most: 112 × 4 = 448.
        assertEquals(112, CalendarBridge.fitting(List(200) { 4 }))
        assertEquals(450, CalendarBridge.fitting(List(1000) { 1 }))
        // 448 and one of 3 that does not fit: the small one after it waits
        // too, so those left are the last ones.
        assertEquals(112, CalendarBridge.fitting(List(112) { 4 } + listOf(3, 1)))
    }

    @Test
    fun theirOwnEventsAreNotTheApps() {
        assertNull(CalendarBridge.split(null, mark))
        assertNull(CalendarBridge.split("看牙醫", mark))
        // The mark not on the last line: someone's note quoting it.
        assertNull(CalendarBridge.split("備註\n記帳本#r:gym:2026-12-5\n我的筆記", mark))
    }
}
