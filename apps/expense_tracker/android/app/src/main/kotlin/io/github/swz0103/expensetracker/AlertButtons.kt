package io.github.swz0103.expensetracker

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject

/**
 * The buttons of a notification, as the app writes them with each alert
 * (`AlertAction` in lib/src/features/reminders/model/alert.dart): `book`
 * books recurring items and `record` records an entry again, both through
 * the ledger's inbox while it stays locked; `open` opens the app. What
 * each says is the app's; this side only does it.
 */
object AlertButtons {
    const val DO = "do"
    const val BOOK = "book"
    const val OPEN = "open"
    const val RECORD = "record"

    const val EXTRA_ENTRY = "entry"
    const val EXTRA_DONE = "done"
    const val EXTRA_DONE_TEXT = "doneText"
    const val EXTRA_UNDO = "undo"
    const val EXTRA_NAME = "name"
    const val EXTRA_KEY = "key"

    /** What the notice of something recorded is tagged: a reminder's own
     *  tag, so it goes when the plan is next handed over. */
    const val DONE_TAG = "nudge:done"

    /** An id the app writes: letters, digits, `-` and `_`. */
    private val ID = Regex("^[A-Za-z0-9_-]{1,100}$")
    private val DAY = Regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}$")

    /** The inbox's items that book [recurring] on [day], each a list with
     *  a comma between, one for one; null when they do not read. */
    fun bookings(recurring: String, day: String): List<String>? {
        val ids = recurring.split(',')
        val days = day.split(',')
        if (ids.size != days.size || !ids.all(ID::matches) || !days.all(DAY::matches)) return null
        // Ids and days only: no character JSON would need to escape.
        return ids.zip(days) { id, on -> "{\"kind\":\"confirm\",\"recurring\":\"$id\",\"day\":\"$on\"}" }
    }

    /** The inbox's item that records [entry] again on [day]; null when
     *  they do not read. */
    fun recording(entry: String, day: String): String? =
        if (ID.matches(entry) && DAY.matches(day)) {
            "{\"kind\":\"again\",\"entry\":\"$entry\",\"day\":\"$day\"}"
        } else {
            null
        }

    /** Adds [actions] to [builder], the notification [id] of the alert
     *  [key] in [channel], tagged [tag]. */
    fun addTo(
        builder: NotificationCompat.Builder,
        context: Context,
        id: Int,
        tag: String,
        channel: String,
        key: String,
        actions: JSONArray,
    ) {
        for (i in 0 until actions.length()) {
            val action = actions.getJSONObject(i)
            val pressed = when (action.optString(DO)) {
                BOOK -> booking(context, id, tag, action.optString("recurring"), action.optString("day"), key)
                OPEN -> MainActivity.opening(
                    context,
                    action.optString("quick"),
                    ReminderAlarms.tapCode(id),
                    ReminderAlarms.alertUri(OPEN, key),
                )
                RECORD -> recording(context, id, tag, channel, action, key)
                // One this version does not know: not shown.
                else -> continue
            }
            builder.addAction(0, action.optString("label"), pressed)
        }
    }

    /** The button that books [recurring] on [day] ([ConfirmReceiver]). */
    fun booking(
        context: Context,
        id: Int,
        tag: String,
        recurring: String,
        day: String,
        key: String,
    ): PendingIntent = broadcast(
        context,
        ReminderAlarms.confirmCode(id),
        // Keyed to the alert, not only to its slot ([ReminderAlarms.alertUri]).
        Intent(context, ConfirmReceiver::class.java)
            .setData(Uri.parse(ReminderAlarms.alertUri(ReminderAlarms.CONFIRM, key)))
            .putExtra(Reminders.EXTRA_ID, id)
            .putExtra(Reminders.EXTRA_TAG, tag)
            .putExtra(Reminders.EXTRA_RECURRING, recurring)
            .putExtra(Reminders.EXTRA_DAY, day),
    )

    private fun recording(
        context: Context,
        id: Int,
        tag: String,
        channel: String,
        action: JSONObject,
        key: String,
    ): PendingIntent = broadcast(
        context,
        ReminderAlarms.confirmCode(id),
        Intent(context, RecordReceiver::class.java)
            .setData(Uri.parse(ReminderAlarms.alertUri(RECORD, key)))
            .putExtra(Reminders.EXTRA_ID, id)
            .putExtra(Reminders.EXTRA_TAG, tag)
            .putExtra(Reminders.EXTRA_CHANNEL, channel)
            .putExtra(EXTRA_KEY, key)
            .putExtra(EXTRA_ENTRY, action.optString("entry"))
            .putExtra(Reminders.EXTRA_DAY, action.optString("day"))
            .putExtra(EXTRA_DONE, action.optString("done"))
            .putExtra(EXTRA_DONE_TEXT, action.optString("doneText"))
            .putExtra(EXTRA_UNDO, action.optString("undo")),
    )

    /** The button that takes the inbox's item [name] back ([UndoReceiver]). */
    fun undoing(context: Context, id: Int, name: String): PendingIntent = broadcast(
        context,
        ReminderAlarms.confirmCode(id),
        Intent(context, UndoReceiver::class.java)
            .setData(Uri.parse(ReminderAlarms.alertUri(EXTRA_UNDO, name)))
            .putExtra(Reminders.EXTRA_ID, id)
            .putExtra(EXTRA_NAME, name),
    )

    private fun broadcast(context: Context, code: Int, intent: Intent): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            code,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
}

/**
 * 「確認入帳」 or 「全部入帳」 on a morning's notice: each item and its day go
 * into the ledger's inbox, sealed, to be booked when the ledger is next
 * opened or comes back to the front; the notification goes. Nothing is
 * booked here: the ledger stays locked. One that cannot be written leaves
 * the notification, to be pressed again (a day booked twice is booked
 * once).
 */
class ConfirmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = ReceiverWork.of(this) { receive(context, intent) }

    private fun receive(context: Context, intent: Intent) {
        val items = AlertButtons.bookings(
            intent.getStringExtra(Reminders.EXTRA_RECURRING) ?: return,
            intent.getStringExtra(Reminders.EXTRA_DAY) ?: return,
        ) ?: return
        val posted = try {
            items.all { InboxWriter.post(context, it.toByteArray(Charsets.UTF_8)) != null }
        } catch (e: Exception) {
            false
        }
        if (!posted) return
        val tag = intent.getStringExtra(Reminders.EXTRA_TAG) ?: ""
        manager(context).cancel(tag.ifEmpty { null }, intent.getIntExtra(Reminders.EXTRA_ID, 0))
    }
}

/**
 * 「記 早餐店 65」 on the daily nudge: that entry goes into the ledger's
 * inbox to be recorded again, and the notification says it is, with
 * 「復原」. Pressed twice before it changes, it is one item all the same:
 * the item is named by the alert.
 */
class RecordReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = ReceiverWork.of(this) { receive(context, intent) }

    private fun receive(context: Context, intent: Intent) {
        val day = intent.getStringExtra(Reminders.EXTRA_DAY) ?: return
        val item = AlertButtons.recording(intent.getStringExtra(AlertButtons.EXTRA_ENTRY) ?: return, day) ?: return
        val key = intent.getStringExtra(AlertButtons.EXTRA_KEY) ?: return
        val name = try {
            InboxWriter.post(context, item.toByteArray(Charsets.UTF_8), InboxWriter.nameOf(day, key))
        } catch (e: Exception) {
            null
        } ?: return
        val id = intent.getIntExtra(Reminders.EXTRA_ID, 0)
        val tag = intent.getStringExtra(Reminders.EXTRA_TAG) ?: ""
        manager(context).cancel(tag.ifEmpty { null }, id)
        Reminders.showRecorded(
            context,
            id,
            name,
            channel = intent.getStringExtra(Reminders.EXTRA_CHANNEL) ?: "",
            title = intent.getStringExtra(AlertButtons.EXTRA_DONE) ?: "",
            text = intent.getStringExtra(AlertButtons.EXTRA_DONE_TEXT) ?: "",
            undo = intent.getStringExtra(AlertButtons.EXTRA_UNDO) ?: "",
        )
    }
}

/**
 * 「復原」 after [RecordReceiver]: the item leaves the inbox, and the
 * notification goes. Once the ledger has read it, the notification went
 * with the next plan and the app itself offers 「復原」.
 */
class UndoReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = ReceiverWork.of(this) {
        InboxWriter.takeBack(context, intent.getStringExtra(AlertButtons.EXTRA_NAME) ?: "")
        manager(context).cancel(AlertButtons.DONE_TAG, intent.getIntExtra(Reminders.EXTRA_ID, 0))
    }
}

private fun manager(context: Context) =
    context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
