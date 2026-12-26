package io.github.swz0103.expensetracker

import android.content.Context
import android.util.TypedValue
import kotlin.math.max

/**
 * How much room the widgets need, in dp, at the phone's text size: the
 * words grow with it, and what no longer fits is left out rather than cut
 * off. [words] is how much larger than 1 the phone draws small words.
 */
internal class WidgetRoom(private val words: Float) {
    /** The width for [count] entries of 一鍵記 side by side, their shop over
     *  the amount, or beside it ([flat]). */
    fun widthOf(count: Int, flat: Boolean = false): Float =
        SIDES + count * ((if (flat) 62 else 39) * words + TILE)

    /** A label over a figure beside the two buttons, with a line under them
     *  when there is a [detail]. */
    private fun head(detail: Boolean) = max(TOUCH, (if (detail) 57 else 45) * words)

    /** 本月概況: its figure over the bar and a line; and with the [week]. */
    fun summary(week: Boolean): Float {
        val month = 36 + head(detail = false) + 13 * words
        return if (week) month + 42 + 26 * words else month
    }

    /** 本月概況 made a square: what is left of the budget over the buttons. */
    fun square(): Float = 62 + 48 * words

    /** 今天和本月 with today alone. */
    fun today(): Float = 16 + head(detail = true)

    /** 今天和本月 without 一鍵記, with it, and with its line as well. */
    fun combined(usual: Boolean, line: Boolean): Float {
        val today = today()
        val month = 14 + 13 * words
        return when {
            line -> today + month + 4 + TOUCH + tile()
            // What was just recorded stands in the month's place.
            usual -> today + max(month, TOUCH) + 4 + tile()
            else -> today + month
        }
    }

    /** 一鍵記 with the line over its entries, or in one low row. */
    fun usual(line: Boolean): Float = if (line) TOUCH + tile() + 4 else tile() + 8

    private fun tile() = max(TOUCH, 34 * words + 2)

    companion object {
        /** A finger's room. */
        private const val TOUCH = 48f

        /** The card's sides, less one gap between entries. */
        private const val SIDES = 22

        /** An entry's own sides, and the gap after it. */
        private const val TILE = 18

        fun of(context: Context): WidgetRoom {
            val metrics = context.resources.displayMetrics
            val drawn = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, SMALL, metrics)
            return WidgetRoom(max(1f, drawn / metrics.density / SMALL))
        }

        /** The size of the widgets' small words. */
        private const val SMALL = 12f
    }
}
