package io.github.swz0103.expensetracker

import android.Manifest
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.rule.GrantPermissionRule
import org.json.JSONArray
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.Calendar
import java.util.Locale

/**
 * Notifications on the phone itself (Reminders.kt): posted on the channel
 * of their kind with their tag, and taken away once no longer wanted. The
 * channels are the app's to hand over (reminder_rules.dart); the test
 * hands over the one it posts in, as the app does before any alert.
 */
@RunWith(AndroidJUnit4::class)
class RemindersDeviceTest {
    @get:Rule
    val permission: GrantPermissionRule =
        if (Build.VERSION.SDK_INT >= 33) {
            GrantPermissionRule.grant(Manifest.permission.POST_NOTIFICATIONS)
        } else {
            GrantPermissionRule.grant()
        }

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    @Before
    fun channels() = Reminders.ensureChannels(context, listOf(mapOf("id" to CHANNEL, "name" to "到期提醒")))

    @After
    fun clear() = manager.cancelAll()

    @Test
    fun aDueItemIsShownOnTheRemindersChannelWithItsTag() {
        assertTrue(Reminders.allowed(context))
        Reminders.show(context, 4242, "扣款：Netflix 390", "定期交易", "", tag = "due:test-netflix", channel = CHANNEL)
        val shown = manager.settled { all -> all.any { it.id == 4242 } }.single { it.id == 4242 }
        assertEquals("due:test-netflix", shown.tag)
        if (Build.VERSION.SDK_INT >= 26) {
            assertEquals(CHANNEL, shown.notification.channelId)
        }
    }

    @Test
    fun aNoticeNoLongerWantedIsTakenAway() {
        Reminders.show(context, 4243, "繳卡費", "", "", tag = "due:test-card", channel = CHANNEL)
        Reminders.show(context, 4244, "扣款", "", "", tag = "due:test-kept", channel = CHANNEL)
        Reminders.replace(context, emptyList(), wanted = setOf("due:test-kept"))
        // The notification service applies posts and cancels on its own
        // thread: wait for it to settle rather than read it at once.
        val tags = manager.settledTags { "due:test-kept" in it && "due:test-card" !in it }
        assertTrue("due:test-kept" in tags)
        assertTrue("due:test-card" !in tags)
    }

    @Test
    fun anotherNoticeOfTheAppStaysWhenThePlanIsHandedOver() {
        // Review 56 finding 2: as the sideload build posts 「新版本」.
        Reminders.show(context, 900, "新版本", "", "", tag = "updates", channel = CHANNEL)
        Reminders.show(context, 4246, "繳卡費", "", "", tag = "due:test-gone", channel = CHANNEL)
        Reminders.replace(context, emptyList(), wanted = emptySet())
        val tags = manager.settledTags { "updates" in it && "due:test-gone" !in it }
        assertTrue("updates" in tags)
        assertTrue("due:test-gone" !in tags)
    }

    @Test
    fun aDueItemIsConfirmedAndShownLockedInTheAppsWords() {
        // NAT-1: the app hands its words over with the plan; they are kept
        // for the alarms going off while it is closed.
        Reminders.keepWords(
            context,
            mapOf("confirm" to "入帳了", "publicTitle" to "提醒", "publicText" to "打開看看"),
        )
        Reminders.show(
            context, 4245, "扣款：Netflix 390", "定期交易", "",
            tag = "due:test-words", recurring = "netflix", day = "2026-11-25", channel = CHANNEL,
        )
        val shown = manager.settled { all -> all.any { it.id == 4245 } }.single { it.id == 4245 }.notification
        assertEquals("入帳了", shown.actions.single().title.toString())
        assertEquals("提醒", shown.publicVersion.extras.getCharSequence("android.title").toString())
        assertEquals("打開看看", shown.publicVersion.extras.getCharSequence("android.text").toString())
        Reminders.keepWords(context, NativeWords.run {
            mapOf("confirm" to REMINDER_CONFIRM, "publicTitle" to REMINDER_PUBLIC_TITLE, "publicText" to REMINDER_PUBLIC_TEXT)
        })
    }

    @Test
    fun theWordsKeptForLaterAreSealed() {
        val prefs = context.getSharedPreferences("reminders", Context.MODE_PRIVATE)
        // As 0.19 kept them: in plain words only, read once and sealed.
        prefs.edit().clear().putString("alerts", """[{"at":1,"title":"扣款：Netflix 390"}]""").commit()
        assertEquals("扣款：Netflix 390", ReminderStore.read(context).getJSONObject(0).getString("title"))
        val later = System.currentTimeMillis() + 86_400_000L
        Reminders.replace(context, listOf(mapOf("at" to later, "title" to "繳卡費 12,800", "text" to "日常信用卡")))
        val written = prefs.all.values.joinToString(" ")
        assertTrue(written, "12,800" !in written && "Netflix" !in written && "日常信用卡" !in written)
        assertTrue(!prefs.contains("alerts"))
        assertEquals("繳卡費 12,800", ReminderStore.read(context).getJSONObject(0).getString("title"))
        Reminders.replace(context, emptyList())
    }

    @Test
    fun anAlertThatCouldNotBePostedIsPostedWhenHandedOverAgain() {
        // Review 21 finding 1. Before Android 8 every alert has a channel.
        if (Build.VERSION.SDK_INT < 26) return
        fun alert(channel: String) = mapOf(
            "at" to System.currentTimeMillis() - 60_000L,
            "grace" to 3_600_000L,
            "id" to "due:test-missed@1",
            "title" to "繳卡費",
            "tag" to "due:test-missed",
            "channel" to channel,
        )
        // A channel the phone does not have and the app never named:
        // nothing to post in.
        Reminders.replace(context, listOf(alert("test-no-such-channel")))
        assertTrue("due:test-missed" !in manager.settledTags(steady = 500) { "due:test-missed" !in it })
        // Handed over again with its channel, within its grace: posted now.
        Reminders.replace(context, listOf(alert(CHANNEL)))
        assertTrue("due:test-missed" in manager.settledTags { "due:test-missed" in it })
        Reminders.replace(context, emptyList())
    }

    @Test
    fun theDailyNudgeStaysAwayWhileATapOnTheWidgetWaits() {
        val now = Calendar.getInstance().apply { add(Calendar.MINUTE, -1) }
        val nudge = mapOf(
            "at" to now.timeInMillis,
            "y" to now.get(Calendar.YEAR),
            "m" to now.get(Calendar.MONTH) + 1,
            "d" to now.get(Calendar.DAY_OF_MONTH),
            "hour" to now.get(Calendar.HOUR_OF_DAY),
            "minute" to now.get(Calendar.MINUTE),
            "grace" to 3_600_000L,
            "id" to "nudge@test",
            "title" to "今天記帳了嗎？",
            "tag" to "nudge",
            "channel" to CHANNEL,
        )
        val day = "%tF".format(Locale.ROOT, now)
        val inbox = File(context.filesDir, "inbox").apply { mkdirs() }
        val tap = File(inbox, WidgetTaps.nameOf(day, now.timeInMillis, "breakfast"))
        tap.writeText("{}")
        try {
            Reminders.replace(context, listOf(nudge))
            assertTrue("nudge" !in manager.settledTags(steady = 500) { "nudge" !in it })
        } finally {
            tap.delete()
        }
        // The tap taken back, the day has nothing again.
        Reminders.replace(context, listOf(nudge))
        assertTrue("nudge" in manager.settledTags { "nudge" in it })
        Reminders.replace(context, emptyList())
    }

    @Test
    fun twoAlertsThatSwapSlotsKeepTheirOwnButtons() {
        // Review 56 finding 1: A posted in slot 1; the plan moves on and B
        // takes slot 1 while A still shows. B must not rewrite A's
        // 「確認入帳」 or tap, which Android tells apart by request code
        // and intent data, not by extras.
        Reminders.show(
            context, 1, "扣款：A", "", "",
            tag = "due:test-a", recurring = "test-a", day = "2026-11-24", channel = CHANNEL, key = "due:test-a@1",
        )
        val a = manager.settled { all -> all.any { it.tag == "due:test-a" } }.single { it.tag == "due:test-a" }
        Reminders.show(
            context, 1, "扣款：B", "", "",
            tag = "due:test-b", recurring = "test-b", day = "2026-11-25", channel = CHANNEL, key = "due:test-b@2",
        )
        val shown = manager.settled { all -> all.count { it.tag?.startsWith("due:test-") == true } == 2 }
        val b = shown.single { it.tag == "due:test-b" }
        val aNow = shown.single { it.tag == "due:test-a" }
        val aAction = aNow.notification.actions.single().actionIntent
        assertNotEquals(aAction, b.notification.actions.single().actionIntent)
        assertNotEquals(aNow.notification.contentIntent, b.notification.contentIntent)
        // A's button is still the one made for A, as it was before B came.
        assertEquals(a.notification.actions.single().actionIntent, aAction)
        val forA = Intent(context, ConfirmReceiver::class.java).setData(
            Uri.parse(
                ReminderAlarms.alertUri(
                    ReminderAlarms.CONFIRM,
                    ReminderAlarms.alertKey("due:test-a@1", "due:test-a", "test-a", "2026-11-24"),
                ),
            ),
        )
        val found = PendingIntent.getBroadcast(
            context, 2001, forA, PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        assertEquals(aAction, found)
    }

    /** An alert of an hour ago, still within its grace. */
    private fun alert(tag: String, id: String, vararg more: Pair<String, Any>) = mapOf(
        "at" to System.currentTimeMillis() - 3_600_000L,
        "grace" to 86_400_000L,
        "id" to id,
        "title" to "今天 2 件事",
        "text" to "扣款：房租 12,000\n扣款：健身房 900",
        "tag" to tag,
        "channel" to CHANNEL,
        *more,
    )

    private fun shown(tag: String) = manager.activeNotifications.filter { it.tag == tag }

    private fun title(tag: String) =
        shown(tag).singleOrNull()?.notification?.extras?.getCharSequence("android.title")?.toString()

    @Test
    fun aNoticeStillWantedIsWordedAgainWhereItStands() {
        val tag = "due:test-day"
        Reminders.replace(context, listOf(alert(tag, "$tag@1")), wanted = setOf(tag))
        val first = manager.settled { all -> all.any { it.tag == tag } }.single { it.tag == tag }
        // One of the two was booked: the same notice, told as it now is.
        Reminders.replace(
            context,
            listOf(alert(tag, "$tag@1", "title" to "今天 1 件事", "text" to "扣款：健身房 900")),
            wanted = setOf(tag),
        )
        manager.settled { title(tag) == "今天 1 件事" }
        assertEquals("今天 1 件事", title(tag))
        assertEquals(first.id, shown(tag).single().id)
        Reminders.replace(context, emptyList())
    }

    @Test
    fun aLaterNoticeOfTheSameThingTakesTheFirstOnesPlace() {
        // A budget near its end, then used up: another id, the same tag.
        val tag = "budget:test-food"
        Reminders.replace(context, listOf(alert(tag, "near")), wanted = setOf(tag))
        manager.settled { all -> all.any { it.tag == tag } }
        val later = System.currentTimeMillis() + 86_400_000L
        Reminders.replace(
            context,
            listOf(
                mapOf("at" to later, "title" to "繳卡費", "channel" to CHANNEL, "id" to "later"),
                alert(tag, "over", "title" to "已超支"),
            ),
            wanted = setOf(tag),
        )
        manager.settled { title(tag) == "已超支" }
        assertEquals("已超支", title(tag))
        Reminders.replace(context, emptyList())
    }

    @Test
    fun inTheQuietHoursAnAlertWaitsButTheOnesThatDoNotKeepThem() {
        val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
        // Quiet from this hour for two: whenever the test runs, now is in.
        Reminders.replace(
            context,
            listOf(
                alert("due:test-quiet", "quiet@1", "quiet" to true),
                alert("nudge", "nudge@1", "quiet" to false),
            ),
            quietFrom = hour,
            quietUntil = (hour + 2) % 24,
        )
        val tags = manager.settledTags { "nudge" in it }
        assertTrue("nudge" in tags)
        assertTrue("due:test-quiet" !in tags)
        // Over, it is posted.
        Reminders.replace(context, listOf(alert("due:test-quiet", "quiet@1", "quiet" to true)))
        assertTrue("due:test-quiet" in manager.settledTags { "due:test-quiet" in it })
        Reminders.replace(context, emptyList())
    }

    @Test
    fun anEntryIsRecordedAgainFromTheNudgeOnceAndTakenBack() {
        // The inbox's public key, as the app writes it for the open ledger:
        // the worked example's (InboxWriterTest.kt).
        val key = File(context.filesDir, "inbox.pub")
        val kept = if (key.exists()) key.readText() else null
        val folder = File(context.filesDir, "inbox")
        fun items() = folder.listFiles { file -> file.name.endsWith(".json") }?.map { it.name }?.toSet() ?: emptySet()
        try {
            key.writeText("B6N8vBQgk8i3VdwbEOhstCY3StFqqFPtC9/AsrhtHHw=")
            val before = items()
            Reminders.show(
                context, 4250, "今天記帳了嗎？", "最近常記：早餐店 65", "expense", tag = "nudge", channel = CHANNEL,
                key = "nudge@test",
                actions = JSONArray(
                    listOf(
                        JSONObject(
                            mapOf(
                                "do" to "record", "label" to "記 早餐店 65", "entry" to "e1", "day" to "2026-11-23",
                                "done" to "記好了：早餐店 65", "doneText" to "下次打開 App 就會寫進帳本", "undo" to "復原",
                            ),
                        ),
                        JSONObject(mapOf("do" to "open", "label" to "記一筆", "quick" to "expense")),
                    ),
                ),
            )
            val nudge = manager.settled { all -> all.any { it.id == 4250 } }.single { it.id == 4250 }.notification
            assertEquals(listOf("記 早餐店 65", "記一筆"), nudge.actions.map { it.title.toString() })
            nudge.actions.first().actionIntent.send()
            val done = manager.settled { title(AlertButtons.DONE_TAG) != null }.single { it.id == 4250 }
            assertEquals("記好了：早餐店 65", title(AlertButtons.DONE_TAG))
            assertTrue(shown("nudge").isEmpty())
            assertEquals(1, (items() - before).size)
            // Pressed again before it went: the same item.
            nudge.actions.first().actionIntent.send()
            manager.settled(steady = 500) { true }
            assertEquals(1, (items() - before).size)
            done.notification.actions.single().actionIntent.send()
            manager.settled { title(AlertButtons.DONE_TAG) == null }
            assertEquals(before, items())
        } finally {
            if (kept == null) key.delete() else key.writeText(kept)
        }
    }

    private companion object {
        /** The channel of due reminders, as the app names it. */
        const val CHANNEL = "due"
    }
}
