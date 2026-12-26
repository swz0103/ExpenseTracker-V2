package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * The widgets' 記支出 and 記收入 buttons, the entries of 一鍵記 and its
 * 復原 can be tapped across at least
 * 48dp, Android's smallest touch target, whatever size their round mark
 * is drawn (the home screen is outside the app's own accessibility
 * checks).
 */
class WidgetTouchTargetTest {
    private val android = "http://schemas.android.com/apk/res/android"

    private fun dp(value: String): Int {
        assertTrue("$value is not in dp", value.endsWith("dp"))
        return value.removeSuffix("dp").toInt()
    }

    /** The elements of [layout] with one of [ids], by their id. */
    private fun views(layout: String, ids: Set<String>): Map<String, Element> {
        val factory = DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
        val doc = factory.newDocumentBuilder().parse(File("src/main/res/layout/$layout.xml"))
        val all = doc.getElementsByTagName("*")
        return (0 until all.length).map { all.item(it) as Element }
            .associateBy { it.getAttributeNS(android, "id").removePrefix("@+id/") }
            .filterKeys { it in ids }
    }

    /** The least height [view] is laid out at: its own, or the row's it fills. */
    private fun height(view: Element): Int {
        val least = view.getAttributeNS(android, "minHeight")
        if (least.isNotEmpty()) return dp(least)
        var at = view
        while (at.getAttributeNS(android, "layout_height") == "match_parent") at = at.parentNode as Element
        return dp(at.getAttributeNS(android, "layout_height"))
    }

    @Test
    fun theButtonsAreAtLeast48dp() {
        val round = mapOf(
            "quick_widget" to "short", "widget_square" to "short",
            "summary_widget" to "summary", "combined_widget" to "combined",
        )
        for ((layout, name) in round) {
            val ids = setOf("${name}_expense", "${name}_income")
            val found = views(layout, ids)
            assertEquals(layout, ids, found.keys)
            for ((id, view) in found) for (side in listOf("layout_width", "layout_height")) {
                val size = dp(view.getAttributeNS(android, side))
                assertTrue("$layout $id $side is ${size}dp", size >= 48)
            }
        }
    }

    @Test
    fun undoIsAtLeast48dpHigh() {
        val undo = mapOf(
            "combined_widget" to setOf("usual_undo"),
            "usual_widget" to setOf("usual_undo", "usual_back"),
        )
        for ((layout, ids) in undo) {
            val found = views(layout, ids)
            assertEquals(layout, ids, found.keys)
            for ((id, view) in found) {
                assertTrue("$layout $id is ${height(view)}dp", height(view) >= 48)
            }
        }
    }

    @Test
    fun anEntryToRecordIsNeverLowerThan48dp() {
        for ((layout, count) in mapOf("usual_widget" to 4, "combined_widget" to 3)) {
            val ids = (0 until count).map { "usual$it" }.toSet()
            val found = views(layout, ids)
            assertEquals(layout, ids, found.keys)
            for ((id, view) in found) {
                assertTrue("$layout $id", dp(view.getAttributeNS(android, "minHeight")) >= 48)
            }
        }
    }
}
