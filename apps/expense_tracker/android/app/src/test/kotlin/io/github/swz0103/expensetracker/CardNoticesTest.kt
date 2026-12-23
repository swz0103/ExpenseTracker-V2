package io.github.swz0103.expensetracker

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.util.Calendar
import java.util.GregorianCalendar

/** Which of the phone's notices are kept for the ledger, and as what. */
class CardNoticesTest {
    private val bank = "com.cathaybk.mymobibank.android"
    private val told = "【刷卡通知】金額NT$75元 卡號末四碼1234於 2026/12/20 16:53" +
        "在GOOGLE*YOUTUBE MEMBER刷卡，點擊查看消費明細"

    @Test
    fun aCardNoticeOfTheBankIsKeptAsItWasWritten() {
        assertEquals(told, CardNotices.cardText(bank, "國泰世華銀行", told, null))
        // Cut short on the closed notice, whole on the open one.
        assertEquals(told, CardNotices.cardText(bank, "國泰世華銀行", told.take(20), told))
        // From the bank's mark on, wherever it stands.
        assertEquals(told, CardNotices.cardText(bank, null, "您好 $told ", null))
        assertEquals(
            told,
            CardNotices.cardText(bank, "【刷卡通知】", told.removePrefix("【刷卡通知】"), null),
        )
    }

    @Test
    fun everyOtherNoticeIsLetGo() {
        assertNull(CardNotices.cardText(bank, "國泰世華銀行", "您的驗證碼為 123456", null))
        assertNull(CardNotices.cardText(bank, "【入帳通知】", "餘額 NT$1,000", null))
        assertNull(CardNotices.cardText(bank, null, null, null))
        // Another app that writes the same words is not the bank.
        assertNull(CardNotices.cardText("com.example.chat", "國泰世華銀行", told, null))
    }

    @Test
    fun aLongOneIsCut() {
        val long = told + "字".repeat(CardNotices.MOST_TEXT)
        assertEquals(CardNotices.MOST_TEXT, CardNotices.cardText(bank, null, long, null)!!.length)
    }

    @Test
    fun theSameNoticeIsOneItemAndASecondPurchaseAnother() {
        val id = CardNotices.idOf("0|$bank|1|null|10", told)
        assertEquals(id, CardNotices.idOf("0|$bank|1|null|10", told))
        assertNotEquals(id, CardNotices.idOf("0|$bank|2|null|10", told))
        assertNotEquals(id, CardNotices.idOf("0|$bank|1|null|10", "$told。"))
        assertTrue(InboxWriter.names("notice-$id.json"))
    }

    @Test
    fun itsMinuteIsThePhonesOwn() {
        val at = GregorianCalendar(2026, Calendar.DECEMBER, 5, 9, 7, 59)
        assertEquals("2026-12-05T09:07", CardNotices.minuteOf(at.timeInMillis))
    }

    @Test
    fun onlyThePhoneItselfCanBindTheListener() {
        val node = File("src/main/AndroidManifest.xml").readText()
            .substringAfter("android:name=\".CardNotices\"").substringBefore("</service>")
        assertTrue(node.contains("android:exported=\"false\""))
        assertTrue(node.contains("android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"))
        assertTrue(node.contains("android.service.notification.NotificationListenerService"))
    }
}
