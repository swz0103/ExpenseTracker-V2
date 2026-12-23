package io.github.swz0103.expensetracker

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri

/**
 * What was recorded with a tap on 一鍵記 and still waits in the ledger's
 * inbox. The inbox itself is all that is kept of it: an item's file is
 * named by its day, the moment of the tap and a digest of the entry it
 * records again, so the widget can say what was recorded and take it back
 * until the app has read it. The name says nothing of the entry to anyone
 * without the book.
 */
internal object WidgetTaps {
    /** A tap on the entry whose id digests to [digest], [at] that moment. */
    data class Tap(val name: String, val at: Long, val digest: String)

    /** A second tap on the same entry within this is the first one's
     *  bounce (1 second): a home screen may take a moment to answer. */
    const val BOUNCE = 1000L

    private val NAME = Regex("^([0-9]{4}-[0-9]{2}-[0-9]{2})-tap-([0-9]{1,15})-([0-9a-f]{16})\\.json$")

    fun nameOf(day: String, at: Long, entry: String): String = "$day-tap-$at-${digest(entry)}.json"

    /** What [entry]'s taps are known by in their names. */
    fun digest(entry: String): String = InboxWriter.digest(entry, 8)

    /** The taps of [day] among the inbox's file [names], in their order. */
    fun of(names: List<String>, day: String): List<Tap> = names.mapNotNull { name ->
        val parts = NAME.matchEntire(name)?.groupValues
        if (parts == null || parts[1] != day) null else Tap(name, parts[2].toLong(), parts[3])
    }.sortedBy { it.at }

    /** Whether a tap on [entry] at [now] is one of [taps] again. */
    fun bounced(taps: List<Tap>, entry: String, now: Long): Boolean =
        taps.any { it.digest == digest(entry) && now - it.at in 0 until BOUNCE }

    /** The taps of [day] that wait for the app. */
    fun waiting(context: Context, day: String): List<Tap> = of(InboxWriter.waiting(context), day)

    /** Records [entry] again on [day]: false when it could not be kept. */
    @Synchronized
    fun record(context: Context, entry: String, day: String, now: Long = System.currentTimeMillis()): Boolean {
        val item = AlertButtons.recording(entry, day) ?: return false
        if (bounced(waiting(context, day), entry, now)) return true
        return InboxWriter.post(context, item.toByteArray(Charsets.UTF_8), nameOf(day, now, entry)) != null
    }

    const val RECORD = "io.github.swz0103.expensetracker.WIDGET_RECORD"
    const val UNDO = "io.github.swz0103.expensetracker.WIDGET_UNDO"

    /** A tap on [entry], in the widget's place [slot]. */
    fun recording(context: Context, entry: String, slot: Int): PendingIntent =
        broadcast(context, RECORD, slot, Intent().putExtra(AlertButtons.EXTRA_ENTRY, entry))

    /** 「復原」 of the tap kept as [name]. */
    fun undoing(context: Context, name: String): PendingIntent =
        broadcast(context, UNDO, 0, Intent().putExtra(AlertButtons.EXTRA_NAME, name))

    // One for each action and place: the data tells them apart, and the
    // extras are the latest drawn.
    private fun broadcast(context: Context, action: String, slot: Int, extras: Intent): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, WidgetTapReceiver::class.java)
                .setAction(action)
                .setData(Uri.parse("widget:$slot"))
                .putExtras(extras),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
}

/**
 * A tap on 一鍵記: the entry goes into the ledger's inbox to be recorded
 * again today, while the ledger stays locked, and the widgets say so, with
 * 「復原」 to take the last one back.
 */
class WidgetTapReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = ReceiverWork.of(this) { receive(context, intent) }

    private fun receive(context: Context, intent: Intent) {
        val kept = when (intent.action) {
            WidgetTaps.RECORD -> {
                val entry = intent.getStringExtra(AlertButtons.EXTRA_ENTRY) ?: return
                try {
                    WidgetTaps.record(context, entry, HomeWidgets.today())
                } catch (e: Exception) {
                    false
                }
            }
            WidgetTaps.UNDO -> {
                InboxWriter.takeBack(context, intent.getStringExtra(AlertButtons.EXTRA_NAME) ?: "")
                true
            }
            else -> return
        }
        HomeWidgets.updateAll(context, failed = !kept)
    }
}
