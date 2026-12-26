package io.github.swz0103.expensetracker

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Build
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import kotlin.math.roundToInt

/**
 * The home-screen widget 一鍵記: what is recorded again and again, one tap
 * each. A tap records it while the ledger stays locked ([WidgetTaps]), and
 * the line over them says so, with 「復原」.
 */
class UsualWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        HomeWidgets.update(context, manager, WidgetKind.USUAL, ids)

    /** The last one taken off the home screen ([WidgetMidnight]). */
    override fun onDisabled(context: Context) = WidgetMidnight.arm(context)

    internal companion object {
        /** A place for one entry: its box, its shop and its amount. */
        class Place(val box: Int, val name: Int, val amount: Int)

        val PLACES = listOf(
            Place(R.id.usual0, R.id.usual_name0, R.id.usual_amount0),
            Place(R.id.usual1, R.id.usual_name1, R.id.usual_amount1),
            Place(R.id.usual2, R.id.usual_name2, R.id.usual_amount2),
            Place(R.id.usual3, R.id.usual_name3, R.id.usual_amount3),
        )

        /** At every size: from Android 12 fewer of them where it is narrow,
         *  and without the line over them where it is one low row; before
         *  it, whole. */
        fun views(context: Context, usual: UsualView.Shown): RemoteViews {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return drawn(context, usual, PLACES.size, low = false)
            val room = WidgetRoom.of(context)
            return RemoteViews(
                buildMap {
                    for (most in 2..PLACES.size) for (low in listOf(true, false)) {
                        put(SizeF(room.widthOf(most), room.usual(line = !low)), drawn(context, usual, most, low))
                    }
                },
            )
        }

        private fun drawn(context: Context, usual: UsualView.Shown, most: Int, low: Boolean): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.usual_widget)
            val undo = usual.undoes?.takeIf { low }
            // 「復原」 takes the last place of a row that has no line over it.
            fill(views, context, usual, PLACES, if (undo == null) most else most - 1)
            views.visible(R.id.usual_back, undo != null)
            if (undo != null) {
                views.setTextViewText(R.id.usual_back, usual.undo)
                views.setOnClickPendingIntent(R.id.usual_back, WidgetTaps.undoing(context, undo))
            }
            if (low) {
                // A tap that was not kept has to be said: in their place.
                views.visible(R.id.usual_head, usual.failed)
                views.visible(R.id.usual_places, !usual.failed && usual.items.isNotEmpty())
                val side = px(context, 14)
                val top = px(context, 4)
                views.setViewPadding(R.id.usual_body, side, top, side, top)
            }
            views.setOnClickPendingIntent(R.id.usual_body, MainActivity.opening(context, "", 7))
            return views
        }

        private fun px(context: Context, dp: Int) = (dp * context.resources.displayMetrics.density).roundToInt()

        /** Fills [places], [most] of them at most, with what [usual]
         *  lists, and the line over them; shared with [CombinedWidget]. */
        fun fill(views: RemoteViews, context: Context, usual: UsualView.Shown, places: List<Place>, most: Int) {
            usual.line?.let { views.setTextViewText(R.id.usual_line, it) }
            val undo = usual.undoes
            views.visible(R.id.usual_undo, undo != null)
            if (undo != null) {
                views.setTextViewText(R.id.usual_undo, usual.undo)
                views.setOnClickPendingIntent(R.id.usual_undo, WidgetTaps.undoing(context, undo))
            }
            views.visible(R.id.usual_empty, usual.items.isEmpty())
            views.visible(R.id.usual_places, usual.items.isNotEmpty())
            usual.empty?.let { views.setTextViewText(R.id.usual_empty, it) }
            for ((i, place) in places.withIndex()) {
                val item = usual.items.getOrNull(i)?.takeIf { i < most }
                // One there is room for but nothing to fill it keeps its
                // place: the ones beside it keep their width.
                views.setViewVisibility(
                    place.box,
                    if (item != null) View.VISIBLE else if (i < most) View.INVISIBLE else View.GONE,
                )
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    // The last of them ends where the card's words end.
                    val gap = if (i == most - 1) 0f else 6f
                    views.setViewLayoutMargin(place.box, RemoteViews.MARGIN_END, gap, TypedValue.COMPLEX_UNIT_DIP)
                }
                if (item == null) continue
                views.setTextViewText(place.name, item.name)
                views.setTextViewText(place.amount, item.amount)
                views.visible(place.amount, item.amount.isNotEmpty())
                views.setContentDescription(place.box, item.say)
                views.setOnClickPendingIntent(place.box, WidgetTaps.recording(context, item.entry, i))
            }
        }
    }
}

/** What 一鍵記 shows for a snapshot; kept apart from Android to be tested. */
internal object UsualView {
    /** One entry to record again, in the app's words. */
    data class Item(val entry: String, val name: String, val amount: String, val say: String, val done: String)

    /** 一鍵記 as the app wrote it (`usualFace` in widget_usual.dart). */
    data class Usual(
        val title: String,
        val items: List<Item>,
        val empty: String,
        val many: String,
        val failed: String,
        val waiting: String,
        val undo: String,
    )

    data class Shown(
        val items: List<Item>,
        /** Over the entries: 一鍵記, or what was just recorded; null as
         *  the layout has it, before the app has written any. */
        val line: String?,
        /** Said with no entry to list; null as the layout has it. */
        val empty: String?,
        /** 「復原」, and the inbox's item it takes back; null when nothing
         *  waits there. */
        val undo: String,
        val undoes: String?,
        /** Said under today's figure while something recorded here waits
         *  for the app; null when nothing does. */
        val waiting: String?,
        /** The tap just made was not kept, which [line] says. */
        val failed: Boolean = false,
    ) {
        /** Whether [line] tells of a tap, not only what the widget is. */
        val told = failed || undoes != null
    }

    fun parse(json: JSONObject): Usual {
        val items = json.optJSONArray("items")
        return Usual(
            title = json.optString("title"),
            items = (0 until (items?.length() ?: 0)).mapNotNull { i ->
                items?.optJSONObject(i)?.let {
                    Item(
                        it.optString("entry"), it.optString("name"), it.optString("amount"),
                        it.optString("say"), it.optString("done"),
                    )
                }
            },
            empty = json.optString("empty"),
            many = json.optString("many"),
            failed = json.optString("failed"),
            waiting = json.optString("waiting"),
            undo = json.optString("undo"),
        )
    }

    /**
     * What is shown with [taps] waiting for the app: the last one said
     * over the entries, how many when there are more, and it is the one
     * 「復原」 takes back, so pressing it again takes back the one before.
     * One of an entry no longer listed is only counted. [failed] says the
     * tap just made was not kept.
     */
    fun of(usual: Usual?, taps: List<WidgetTaps.Tap>, failed: Boolean = false): Shown {
        if (usual == null) return Shown(emptyList(), null, null, "", null, null)
        val last = taps.lastOrNull()
        val done = usual.items.firstOrNull { WidgetTaps.digest(it.entry) == last?.digest }?.done
        return Shown(
            items = usual.items,
            line = when {
                failed -> usual.failed
                last == null -> usual.title
                taps.size == 1 && done != null -> done
                else -> usual.many.replace("%s", taps.size.toString())
            },
            empty = usual.empty,
            undo = usual.undo,
            undoes = last?.name,
            waiting = if (last == null) null else usual.waiting,
            failed = failed,
        )
    }
}

internal fun RemoteViews.visible(id: Int, shown: Boolean) =
    setViewVisibility(id, if (shown) View.VISIBLE else View.GONE)
