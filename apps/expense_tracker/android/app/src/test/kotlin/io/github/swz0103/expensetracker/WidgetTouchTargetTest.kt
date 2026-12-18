package io.github.swz0103.expensetracker

import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * The widgets' 記支出 and 記收入 buttons can be tapped across at least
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

    @Test
    fun theButtonsAreAtLeast48dp() {
        for (layout in listOf("quick_widget", "widget_square")) {
            val factory = DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
            val doc = factory.newDocumentBuilder().parse(File("src/main/res/layout/$layout.xml"))
            val views = doc.getElementsByTagName("TextView")
            val found = mutableSetOf<String>()
            for (i in 0 until views.length) {
                val view = views.item(i) as Element
                val id = view.getAttributeNS(android, "id").removePrefix("@+id/")
                if (id !in setOf("short_expense", "short_income")) continue
                found.add(id)
                for (side in listOf("layout_width", "layout_height")) {
                    val size = dp(view.getAttributeNS(android, side))
                    assertTrue("$layout $id $side is ${size}dp", size >= 48)
                }
            }
            assertTrue("$layout: $found", found == setOf("short_expense", "short_income"))
        }
    }
}
