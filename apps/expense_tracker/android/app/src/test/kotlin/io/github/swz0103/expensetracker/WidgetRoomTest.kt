package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** What the widgets leave out where there is no room for it, at the
 *  phone's text size. */
class WidgetRoomTest {
    private val standard = WidgetRoom(1f)
    private val large = WidgetRoom(1.5f)

    @Test
    fun atTheStandardSizeFourEntriesFitFourCells() {
        // Four cells across are 250dp at the least, one high about 100.
        assertEquals(250f, standard.widthOf(4), 0.01f)
        assertEquals(100f, standard.usual(line = true), 0.01f)
        assertEquals(56f, standard.usual(line = false), 0.01f)
    }

    @Test
    fun theWholeOfEachFitsTwoCellsHigh() {
        // Two cells are about 220dp high on a phone.
        assertTrue(standard.square() <= 110)
        assertTrue(standard.summary(week = true) <= 180)
        assertTrue(standard.combined(usual = true, line = true) <= 210)
    }

    @Test
    fun whatIsAddedNeedsMoreRoom() {
        for (room in listOf(standard, large)) {
            assertTrue(room.summary(week = false) < room.summary(week = true))
            assertTrue(room.today() < room.combined(usual = false, line = false))
            assertTrue(room.combined(usual = false, line = false) < room.combined(usual = true, line = false))
            assertTrue(room.combined(usual = true, line = false) < room.combined(usual = true, line = true))
            assertTrue(room.widthOf(2) < room.widthOf(3))
            assertTrue(room.widthOf(3) < room.widthOf(3, flat = true))
        }
    }

    @Test
    fun largerWordsNeedMoreRoom() {
        assertTrue(large.widthOf(4) > standard.widthOf(4))
        assertTrue(large.square() > standard.square())
        assertTrue(large.summary(week = true) > standard.summary(week = true))
        assertTrue(large.combined(usual = true, line = true) > standard.combined(usual = true, line = true))
    }
}
