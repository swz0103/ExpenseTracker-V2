package io.github.swz0103.expensetracker

import android.view.View
import android.widget.FrameLayout
import android.widget.TextView
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.google.crypto.tink.subtle.X25519
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * The home-screen widgets on the phone itself: each can be drawn by a home
 * screen, and a tap on 一鍵記 waits in the inbox until it is taken back.
 */
@RunWith(AndroidJUnit4::class)
class HomeWidgetsDeviceTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val inboxKey = File(context.filesDir, "inbox.pub")
    private val inbox = File(context.filesDir, "inbox")

    @Before
    fun inboxOfItsOwn() {
        clear()
        inboxKey.writeText(InboxWriter.base64(X25519.publicFromPrivate(X25519.generatePrivateKey())))
    }

    @After
    fun clear() {
        inbox.deleteRecursively()
        inboxKey.delete()
    }

    private val item = UsualView.Item("e1", "早餐店", "65", "記 早餐店 65", "記好了：早餐店 65")
    private val usual = UsualView.Usual(
        "一鍵記", listOf(item, item.copy(entry = "e2", name = "捷運")),
        "還沒有", "記好了 %s 筆", "沒記到", "打開 App 才會算進去", "復原",
    )
    private val month = WidgetView.Shown(
        "12 月支出", "12,345", "剩 7,655", 62, budget = "預算 20,000", pace = 65,
        week = listOf(0, 10, 100, -1, -1, -1, -1), weekTotal = "1,390", today = 2,
        shortLabel = "12 月預算剩", shortFigure = "7,655",
        dayLabel = "今天還能花", dayFigure = "500", dayDetail = "今天花了 300", dayProgress = 38,
    )

    private fun drawn(kind: WidgetKind, now: WidgetNow): View {
        lateinit var view: View
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            view = kind.views(context, now).apply(context, FrameLayout(context))
        }
        return view
    }

    private fun View.text(id: Int) = findViewById<TextView>(id).text.toString()

    @Test
    fun everyWidgetCanBeDrawnWithAndWithoutFigures() {
        for (kind in WidgetKind.entries) {
            assertNotNull(drawn(kind, WidgetNow(month, UsualView.of(usual, emptyList()))))
            val none = WidgetNow(WidgetView.of(null, "2026-12", "2026-12-22"), UsualView.of(null, emptyList()))
            assertNotNull(drawn(kind, none))
        }
    }

    @Test
    fun aTapWaitsInTheInboxIsSaidAndIsTakenBack() {
        assertTrue(WidgetTaps.record(context, "e1", DAY, now = 10_000))
        // Its bounce is the same tap.
        assertTrue(WidgetTaps.record(context, "e1", DAY, now = 10_400))
        val waiting = WidgetTaps.waiting(context, DAY)
        assertEquals(1, waiting.size)
        // What it holds is sealed: neither the entry nor the day is read.
        val sealed = File(inbox, waiting.single().name).readText()
        assertFalse(sealed, sealed.contains("e1\"") || sealed.contains("again"))

        val shown = drawn(WidgetKind.USUAL, WidgetNow(month, UsualView.of(usual, waiting)))
        assertEquals("記好了：早餐店 65", shown.text(R.id.usual_line))
        assertEquals(View.VISIBLE, shown.findViewById<View>(R.id.usual_undo).visibility)

        assertTrue(InboxWriter.takeBack(context, waiting.single().name))
        assertTrue(WidgetTaps.waiting(context, DAY).isEmpty())
        val after = drawn(WidgetKind.USUAL, WidgetNow(month, UsualView.of(usual, emptyList())))
        assertEquals("一鍵記", after.text(R.id.usual_line))
        assertEquals(View.GONE, after.findViewById<View>(R.id.usual_undo).visibility)
    }

    @Test
    fun withoutAnInboxNothingIsRecordedAndItSaysSo() {
        inboxKey.delete()
        assertFalse(WidgetTaps.record(context, "e1", DAY))
        val shown = drawn(WidgetKind.USUAL, WidgetNow(month, UsualView.of(usual, emptyList(), failed = true)))
        assertEquals("沒記到", shown.text(R.id.usual_line))
    }

    @Test
    fun aNameThePhoneDoesNotKnowIsNotPutOnTheHomeScreen() {
        assertFalse(HomeWidgets.pin(context, "no-such-widget"))
        assertFalse(HomeWidgets.pin(context, null))
        assertNull(WidgetKind.entries.firstOrNull { it.id != it.id.lowercase() })
    }

    private companion object {
        const val DAY = "2026-12-22"
    }
}
