package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone

/** The widgets are shown again at the next midnight on the phone's clock, and only then. */
class WidgetMidnightTest {
    private val taipei = TimeZone.getTimeZone("Asia/Taipei")
    private val tokyo = TimeZone.getTimeZone("Asia/Tokyo")
    private val utc = TimeZone.getTimeZone("UTC")

    private fun at(text: String, zone: TimeZone): Long =
        SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", Locale.ROOT).apply { timeZone = zone }.parse(text)!!.time

    private fun local(millis: Long, zone: TimeZone): String =
        SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", Locale.ROOT).apply { timeZone = zone }.format(millis)

    @Test
    fun theNextMidnightInTaipei() {
        val next = WidgetMidnight.nextMidnight(at("2026-12-18 15:42:07.123", taipei), taipei)
        assertEquals("2026-12-19 00:00:00.000", local(next, taipei))
        // Taipei is 8 hours ahead of UTC, all year.
        assertEquals("2026-12-18 16:00:00.000", local(next, utc))
    }

    @Test
    fun atMidnightItIsTheNextOne() {
        val now = at("2026-12-19 00:00:00.000", taipei)
        assertEquals(now + 24 * 3600 * 1000L, WidgetMidnight.nextMidnight(now, taipei))
        val justBefore = now - 1
        assertEquals(now, WidgetMidnight.nextMidnight(justBefore, taipei))
    }

    @Test
    fun acrossTheMonthAndTheYear() {
        assertEquals(
            "2027-01-01 00:00:00.000",
            local(WidgetMidnight.nextMidnight(at("2026-12-31 23:59:59.999", taipei), taipei), taipei),
        )
        assertEquals(
            "2028-03-01 00:00:00.000",
            local(WidgetMidnight.nextMidnight(at("2028-02-29 08:00:00.000", taipei), taipei), taipei),
        )
    }

    @Test
    fun aChangedTimeZoneMovesMidnight() {
        // 23:30 in Taipei is already 00:30 the next day in Tokyo: armed
        // again there, the widgets wait for Tokyo's next midnight.
        val now = at("2026-12-18 23:30:00.000", taipei)
        assertEquals("2026-12-19 00:00:00.000", local(WidgetMidnight.nextMidnight(now, taipei), taipei))
        val inTokyo = WidgetMidnight.nextMidnight(now, tokyo)
        assertEquals("2026-12-20 00:00:00.000", local(inTokyo, tokyo))
        val inUtc = WidgetMidnight.nextMidnight(now, utc)
        assertEquals("2026-12-19 00:00:00.000", local(inUtc, utc))
    }

    @Test
    fun aDayWhoseClocksJumpOverMidnightStartsAtItsFirstMoment() {
        // São Paulo's clocks went from 00:00 to 01:00 on 2018-11-04.
        val saoPaulo = TimeZone.getTimeZone("America/Sao_Paulo")
        val next = WidgetMidnight.nextMidnight(at("2018-11-03 20:00:00.000", saoPaulo), saoPaulo)
        assertEquals("2018-11-04 01:00:00.000", local(next, saoPaulo))
        assertEquals("2018-11-03 23:59:59.999", local(next - 1, saoPaulo))
    }

    @Test
    fun alwaysAfterNowAndAtMostADayAway() {
        var now = at("2026-01-01 00:00:00.000", taipei)
        repeat(400) {
            val next = WidgetMidnight.nextMidnight(now, taipei)
            assertTrue(next > now)
            assertTrue(next - now <= 24 * 3600 * 1000L)
            assertTrue(local(next, taipei).endsWith(" 00:00:00.000"))
            now += 23 * 3600 * 1000L + 17 * 60 * 1000L
        }
    }

    @Test
    fun androidsOwnTimerIsOff() {
        // Shown again at midnight only, not every few hours by Android.
        for (info in listOf("summary_widget_info", "quick_widget_info")) {
            val xml = File("src/main/res/xml/$info.xml").readText()
            assertTrue(info, xml.contains("android:updatePeriodMillis=\"0\""))
        }
    }
}
